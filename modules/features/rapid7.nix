{ inputs, self, ... }:
{
  flake.nixosModules.rapid7 =
    {
      config,
      lib,
      pkgs,
      secretsEnabled,
      ...
    }:
    let
      agent = pkgs.callPackage ../../packages/rapid7-insight-agent.nix {
        inherit (inputs) vendor-packages;
      };
      python = pkgs.python3.withPackages (p: [ p.systemd-python ]);
      session = "${python}/bin/python ${./rapid7/session.py}";
      systemd = config.systemd.package;
      secrets = config.sops.secrets;
    in
    {
      config = lib.mkIf secretsEnabled {
        programs.nix-ld.enable = true;
        sops.secrets =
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

        # The agent requires root. Only a capcu login should keep it running.
        systemd.services.rapid7-session = {
          description = "Manage Rapid7 during capcu login sessions";
          wantedBy = [ "multi-user.target" ];
          after = [ "systemd-logind.service" ];
          path = [ systemd ];
          serviceConfig = {
            ExecStart = session;
            Restart = "on-failure";
            RestartSec = 5;
          };
        };

        # The vendor updater expects this exact unit name.
        systemd.services.ir_agent = {
          description = "Rapid7 Insight Agent";
          bindsTo = [ "rapid7-session.service" ];
          wants = [ "network-online.target" ];
          after = [
            "rapid7-session.service"
            "network-online.target"
          ];
          environment = {
            NIX_LD = "/run/current-system/sw/share/nix-ld/lib/ld.so";
            NIX_LD_LIBRARY_PATH = "/run/current-system/sw/share/nix-ld/lib";
            # The realtime tracker uses ctypes.find_library with ld and objdump.
            LD_LIBRARY_PATH = "${pkgs.audit.lib}/lib";
          };
          path = [
            systemd
            pkgs.bash
            pkgs.binutils-unwrapped
            pkgs.gawk
            pkgs.iproute2
            pkgs.kmod
            pkgs.procps
            pkgs.util-linux
          ];
          preStart = ''
            ${pkgs.bash}/bin/bash ${./rapid7/install.sh} ${agent}/components
          '';
          serviceConfig = {
            # Also guard manual starts, secret rotation and automatic retries.
            ExecCondition = "${session} --check";
            # The bootstrap updater probes /bin/systemctl directly.
            TemporaryFileSystem = "/bin:ro";
            BindReadOnlyPaths = [
              "${pkgs.bash}/bin/sh:/bin/sh"
              "${systemd}/bin/systemctl:/bin/systemctl"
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
      };
    };
}
