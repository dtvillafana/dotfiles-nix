{ inputs, self, ... }:
{
  flake.nixosModules.capcuEndpointAgents =
    {
      config,
      lib,
      pkgs,
      secretsEnabled,
      ...
    }:
    let
      # Match Tack's fetchTree output without fetching it during the system build.
      vendor-packages = pkgs.requireFile {
        name = "source";
        hash = inputs._meta.vendor-packages.narHash;
        hashMode = "recursive";
        message = "The vendor-packages pin is fetched by capcu-agent-packages.service.";
      };
      installers = pkgs.linkFarm "capcu-agent-installers" {
        rapid7 = pkgs.callPackage ../../../packages/rapid7-insight-agent.nix { inherit vendor-packages; };
        falcon = pkgs.callPackage ../../../packages/falcon-sensor.nix { inherit vendor-packages; };
        endpoint-central = pkgs.callPackage ../../../packages/endpoint-central-agent.nix {
          inherit vendor-packages;
        };
      };
      # Keep the recipe in the system closure; realize its output at capcu login.
      installerPath = builtins.unsafeDiscardStringContext installers.outPath;
      vendorPath = builtins.unsafeDiscardStringContext vendor-packages.outPath;
      installerRecipe = pkgs.writeText "capcu-agent-installers.nix" ''
        let
          cached = builtins.pathExists "${installerPath}"
            || builtins.pathExists "${vendorPath}";
          source = (import ${../../../.tack} {}).vendor-packages;
        in
        assert cached || toString source == "${vendorPath}";
        import ${builtins.unsafeDiscardOutputDependency installers.drvPath}
      '';
      base = "/usr/local/manageengine/uems_agent";
      secrets = config.sops.secrets;
      python = pkgs.python3.withPackages (p: [ p.systemd-python ]);
      session = "${python}/bin/python ${./session.py}";
      target = "capcu-agents.target";
      monitor = "capcu-agent-session.service";
      provision = "capcu-agent-packages.service";
      maintenance = [
        "dcagentupgrader"
        "endpoint-central-log-upload"
      ];
      uemsServices = [ "dcservice" ] ++ maintenance;
      agents = [
        "ir_agent"
        "falcon-sensor"
        "dcservice"
      ];
    in
    {
      config = lib.mkIf secretsEnabled {
        programs.nix-ld = {
          enable = true;
          libraries = [ pkgs.libnl ];
        };
        sops.secrets = {
          FALCON_CID = {
            sopsFile = self + /secrets/endpoint-agents.json;
            restartUnits = [ "falcon-sensor.service" ];
          };
          ENDPOINT_CENTRAL_SERVERINFO = {
            sopsFile = self + /secrets/endpoint-agents.json;
            restartUnits = [ "dcservice.service" ];
          };
        }
        //
          lib.genAttrs
            [
              "RAPID7_CLIENT_CRT"
              "RAPID7_CLIENT_KEY"
              "RAPID7_CA"
              "RAPID7_CONFIG"
            ]
            (_: {
              sopsFile = self + /secrets/rapid7.json;
              restartUnits = [ "ir_agent.service" ];
            });

        services.logrotate.settings."/var/log/falcon-sensor.log" = {
          frequency = "daily";
          rotate = 7;
          missingok = true;
          postrotate = "${pkgs.procps}/bin/pkill -HUP -x falcon-sensor || true";
        };

        # One login monitor controls all the agents. A failure to enroll one
        # agent must not prevent the others from starting.
        systemd.targets.capcu-agents = {
          description = "Endpoint agents for active capcu sessions";
          bindsTo = [ monitor ];
          after = [ monitor ];
          wants = map (name: "${name}.service") agents ++ map (name: "${name}.timer") maintenance;
        };
        systemd.timers = {
          dcagentupgrader = {
            partOf = [ target ];
            timerConfig.OnCalendar = "hourly";
          };
          endpoint-central-log-upload = {
            partOf = [ target ];
            timerConfig.OnCalendar = "*-*-* 00/2:00:00";
          };
        };

        systemd.services = lib.mkMerge [
          # Check logind on manual starts, secret rotation and automatic retries too.
          (lib.genAttrs (agents ++ maintenance ++ [ "endpoint-central-register" ]) (_: {
            partOf = [ target ];
            after = [ monitor ];
            path = [ config.systemd.package ];
            environment = {
              NIX_LD = "/run/current-system/sw/share/nix-ld/lib/ld.so";
              NIX_LD_LIBRARY_PATH = "/run/current-system/sw/share/nix-ld/lib";
            };
            serviceConfig.ExecCondition = "${session} --check";
          }))
          (lib.genAttrs [ "ir_agent" "falcon-sensor" "endpoint-central-register" ] (_: {
            wants = [ provision ];
            after = [ provision ];
          }))
          # Vendor updaters run /bin/bash scripts. Keep the mapping local to these services.
          (lib.genAttrs ([ "falcon-sensor" ] ++ uemsServices) (_: {
            serviceConfig = {
              TemporaryFileSystem = "/bin:ro";
              BindReadOnlyPaths = [
                "${pkgs.bash}/bin/sh:/bin/sh"
                "${pkgs.bash}/bin/bash:/bin/bash"
              ];
            };
          }))
          (lib.genAttrs ([ "endpoint-central-register" ] ++ uemsServices) (_: {
            path = with pkgs; [
              # Nixpkgs' coreutils omits arch. UEMS uses it to select updates.
              (writeShellScriptBin "arch" "exec ${coreutils}/bin/uname -m")
              bash
              cdrkit
              dmidecode
              flatpak
              gawk
              getconf
              gnutar
              hdparm
              hostname
              iproute2
              lsb-release
              lshw
              lvm2.bin
              net-tools
              networkmanager
              parted
              pciutils
              procps
              shadow
              usbutils
              util-linux
              xz
            ];
          }))
          {
            capcu-agent-session = {
              description = "Manage endpoint agents during capcu login sessions";
              wantedBy = [ "multi-user.target" ];
              after = [ "systemd-logind.service" ];
              path = [ config.systemd.package ];
              serviceConfig = {
                ExecStart = session;
                Restart = "on-failure";
                RestartSec = 5;
              };
            };

            capcu-agent-packages = {
              description = "Provision endpoint agent installers as capcu";
              partOf = [ target ];
              after = [ monitor ];
              path = [
                config.systemd.package
                pkgs.git
              ];
              environment.GIT_TERMINAL_PROMPT = "0";
              serviceConfig = {
                Type = "oneshot";
                User = "capcu";
                StateDirectory = "capcu-agent-installers";
                StateDirectoryMode = "0700";
                RemainAfterExit = true;
                ExecCondition = "${session} --check";
                # Materialize the fixed-output source in the store, not a lazy tree.
                ExecStart = "${lib.getExe config.nix.package} build --option lazy-trees false --file ${installerRecipe} --out-link \${STATE_DIRECTORY}/current";
                TimeoutStartSec = "5min";
              };
            };

            # The Rapid7 updater expects this exact unit name.
            ir_agent = {
              description = "Rapid7 Insight Agent";
              wants = [ "network-online.target" ];
              after = [ "network-online.target" ];
              # The realtime tracker uses ctypes.find_library with ld and objdump.
              environment.LD_LIBRARY_PATH = "${pkgs.audit.lib}/lib";
              path = with pkgs; [
                bash
                binutils-unwrapped
                gawk
                iproute2
                kmod
                procps
                util-linux
              ];
              preStart = ''
                ${pkgs.bash}/bin/bash ${./install-rapid7.sh} ${installerPath}/rapid7/components
              '';
              serviceConfig = {
                # The bootstrap updater probes /bin/systemctl directly.
                TemporaryFileSystem = "/bin:ro";
                BindReadOnlyPaths = [
                  "${pkgs.bash}/bin/sh:/bin/sh"
                  "${config.systemd.package}/bin/systemctl:/bin/systemctl"
                ];
                ExecStart = "/opt/rapid7/ir_agent/ir_agent";
                WorkingDirectory = "-/opt/rapid7/ir_agent";
                LoadCredential = [
                  "client.crt:${secrets.RAPID7_CLIENT_CRT.path}"
                  "client.key:${secrets.RAPID7_CLIENT_KEY.path}"
                  "cafile.pem:${secrets.RAPID7_CA.path}"
                  "config.json:${secrets.RAPID7_CONFIG.path}"
                ];
                KillMode = "control-group";
                KillSignal = "SIGINT";
                Restart = "on-failure";
                RestartSec = "2min";
              };
            };

            falcon-sensor = {
              description = "CrowdStrike Falcon Sensor";
              unitConfig.RequiresMountsFor = "/opt /var";
              path = with pkgs; [
                bash
                gnutar
                gzip
                kmod
                openssl
              ];
              preStart = ''
                ${pkgs.bash}/bin/bash ${./install-falcon.sh} ${installerPath}/falcon
              '';
              serviceConfig = {
                LoadCredential = "cid:${secrets.FALCON_CID.path}";
                Type = "forking";
                ExecStart = "/opt/CrowdStrike/falcond";
                PIDFile = "/run/falcond.pid";
                Delegate = true;
                TimeoutStopSec = "60s";
              };
            };

            endpoint-central-register = {
              description = "Install and register the Endpoint Central agent";
              wants = [ "network-online.target" ];
              after = [ "network-online.target" ];
              serviceConfig = {
                Type = "oneshot";
                LoadCredential = "serverinfo.json:${secrets.ENDPOINT_CENTRAL_SERVERINFO.path}";
                # Isolate the units and symlinks written by dcregister.
                TemporaryFileSystem = [
                  "/etc/systemd/system"
                  "/etc/systemd/user"
                  "/usr/bin"
                ];
                ExecStart = "${pkgs.bash}/bin/bash ${./register-endpoint-central.sh} ${base} ${installerPath}/endpoint-central";
              };
            };
            dcservice = {
              description = "ManageEngine Endpoint Central Linux Agent";
              requires = [ "endpoint-central-register.service" ];
              after = [ "endpoint-central-register.service" ];
              serviceConfig = {
                ExecStart = "${base}/bin/dcservice -t";
                Restart = "on-failure";
                RestartSec = "2min";
              };
            };
            dcagentupgrader = {
              description = "Check for Endpoint Central agent upgrades";
              unitConfig.ConditionFileIsExecutable = "${base}/bin/dcagentupgrader";
              serviceConfig.ExecStart = "${base}/bin/dcagentupgrader";
            };
            endpoint-central-log-upload = {
              description = "Refresh Endpoint Central log uploads";
              unitConfig.ConditionFileIsExecutable = "${base}/bin/dcuiactionhandler";
              serviceConfig.ExecStart = "${base}/bin/dcuiactionhandler -run upload-logs-root -action refresh-upload";
            };
          }
        ];
      };
    };
}
