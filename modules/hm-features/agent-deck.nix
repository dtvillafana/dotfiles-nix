{ inputs, self, ... }:
let
  pilotHost = "deck-pilot.tailcf24ad.ts.net";
in
{
  # Whole-file JSON ({"url","key"}) for `connect grok-bot serve --routine-file`.
  flake.nixosModules.agent-deck-grok-routine-vir =
    {
      lib,
      secretsEnabled ? true,
      ...
    }:
    {
      sops.secrets.agent-deck-grok-routine-vir = lib.mkIf secretsEnabled {
        sopsFile = ../../secrets/agent-deck-grok-routine.json;
        format = "json";
        key = "";
        owner = "vir";
        mode = "0400";
      };
    };

  flake.homeModules.grok-pair =
    { pkgs, ... }:
    {
      home.packages = [
        (pkgs.writeShellApplication {
          name = "grok-pair";
          runtimeInputs = with pkgs; [
            brave
            curl
            iproute2
            openssh
            python3
            tailscale
          ];
          text = ''
            exec python3 ${./grok-pair.py} ${pilotHost} "$@"
          '';
        })
      ];
    };

  flake.homeModules.agent-deck-grok-pilot =
    {
      config,
      osConfig,
      pkgs,
      ...
    }:
    let
      state = "deck-tailnet/pilot";
      bin = "${config.home.profileDirectory}/bin";
      # Explicit so adding a harness upstream requires another owner grant.
      agents = "claude,codex,gemini,opencode,pi,omp,copilot,crush,cursor,hermes,deepseek,antigravity,kimi,devin";
      routineFile = osConfig.sops.secrets.agent-deck-grok-routine-vir.path;
    in
    {
      imports = [ self.homeModules.agent-deck ];

      # The private Serve mapping and node identity live in this user's state.
      # Never use the system Headscale socket or install routes on the host.
      systemd.user.services.deck-tailnet-pilot = {
        Unit.Description = "Private userspace Tailscale node for Agent Deck";
        Service = {
          StateDirectory = state;
          StateDirectoryMode = "0700";
          UMask = "0077";
          NoNewPrivileges = true;
          ExecStart = "${pkgs.tailscale}/bin/tailscaled --tun=userspace-networking --no-logs-no-support --port=0 --statedir=%S/${state} --socket=%S/${state}/node.sock";
          Restart = "on-failure";
          RestartSec = 5;
        };
        Install.WantedBy = [ "default.target" ];
      };

      systemd.user.services.agent-deck-grok-pilot = {
        Unit = {
          Description = "Private Grok Bot connector for the default Agent Deck profile";
          After = [ "deck-tailnet-pilot.service" ];
          Wants = [ "deck-tailnet-pilot.service" ];
        };
        Service = {
          UMask = "0077";
          NoNewPrivileges = true;
          ExecStart = "${bin}/agent-deck -p default connect grok-bot serve --url https://${pilotHost} --scopes read,send,launch --agents ${agents} --all-projects --routine-file ${routineFile}";
          Environment = "PATH=${pkgs.tmux}/bin:${bin}:/run/current-system/sw/bin";
          Restart = "on-failure";
          RestartSec = 5;
        };
        Install.WantedBy = [ "default.target" ];
      };
    };

  flake.nixosModules.agent-deck-telegram-vir =
    {
      lib,
      secretsEnabled ? true,
      ...
    }:
    {
      sops.secrets.agent-deck-telegram-vir = lib.mkIf secretsEnabled {
        sopsFile = ../../secrets/agent-deck-vir.json;
        format = "json";
        key = "";
        owner = "vir";
        mode = "0400";
        restartUnits = [ "home-manager-vir.service" ];
      };
    };

  flake.homeModules.agent-deck-legacy-cpu =
    { pkgs, ... }:
    let
      python = pkgs.python3.withPackages (p: [ p.tomlkit ]);
    in
    {
      programs.agent-deck.mergeConfigPackage = pkgs.writeShellScriptBin "agent-deck-merge-config" ''
        exec ${python}/bin/python ${./agent-deck-merge-config.py} "$@"
      '';
    };

  flake.homeModules.agent-deck =
    {
      config,
      lib,
      llm-agents,
      osConfig,
      pkgs,
      system,
      ...
    }:
    let
      # Conductor bridge interpreter; agent-deck prefers conductor/venv and skips pip when deps import.
      # aiogram matches agent-deck's bridgePythonPins.
      bridgePython = pkgs.python3.withPackages (p: [
        p.toml
        (p.aiogram.overridePythonAttrs {
          version = "3.31.0";
          src = inputs.aiogram-src;
        })
      ]);
      configPath = lib.escapeShellArg "${config.xdg.configHome}/agent-deck/config.toml";
      legacyConfigPath = lib.escapeShellArg "${config.home.homeDirectory}/.agent-deck/config.toml";
      telegramPath = osConfig.sops.secrets."agent-deck-telegram-${config.home.username}".path or null;
      defaultConfig = (pkgs.formats.toml { }).generate "agent-deck-config.toml" {
        default_tool = "claude";
        theme = "dark";
        updates.check_enabled = false;
        claude.dangerous_mode = false;
        gemini.yolo_mode = true;
        # OpenCode 2 is installed only as opencode2. Session moves and the Grok
        # connector resolve the canonical "opencode" tool through this command.
        opencode.command = "opencode2";
        security.auto_trust_folders = true;
        worktree.auto_cleanup = false;
        notifications = {
          enabled = true;
          desktop = config.systemd.user.services ? hokum;
        };
        system_stats = {
          enabled = true;
          format = "compact";
        };
        ui = {
          sidebar_density = "compact";
          show_only_installed_tools = true;
        };
        global_search = {
          enabled = true;
          tier = "auto";
          recent_days = 90;
        };
        recall.enabled = true;
        instances.allow_multiple = true;
        group_defaults.max_concurrent = 15;
        conductor.heartbeat_interval = 15;
      };
      agentDeck = llm-agents.packages.${system}.agent-deck.overrideAttrs (old: rec {
        version = "${old.version}-fork";
        src = inputs.agent-deck-src;
        # Invalidate cached dependencies when the fork's checksums change at the same version.
        goSum = builtins.toFile "go.sum" (builtins.readFile "${src}/go.sum");
        vendorHash = "sha256-L+RZ9yCC8Bmhk82jErhaaa7gp4ZQNymfadEOn03hU7g=";
        doCheck = false;
        ldflags = map (builtins.replaceStrings [ old.version ] [ version ]) old.ldflags;
        nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.makeWrapper ];
        postFixup = (old.postFixup or "") + ''
          wrapProgram "$out/bin/agent-deck" \
            --prefix PATH : ${lib.makeBinPath [ pkgs.libnotify ]}
        '';
      });
    in
    {
      key = "dotfiles-nix-agent-deck";

      options.programs.agent-deck.mergeConfigPackage = lib.mkOption {
        type = lib.types.package;
        description = "Package providing the agent-deck-merge-config activation helper.";
        default = inputs.blood-nix.lib.${system}.buildBloodPackage {
          pname = "agent-deck-merge-config";
          version = "1";
          src = ./agent-deck;
          # This targets the generated helper; Blood itself requires x86-64-v3.
          env.BLOOD_CPU = "generic";
          # `blood test` rejects packages with no test cases.
          doCheck = false;
          doLint = true;
          preCheck = "blood check";
        };
      };

      config = {
        home.packages = [ agentDeck ];

        systemd.user.services.agent-deck-notify = {
          Unit = {
            Description = "Agent Deck desktop notifications";
            # Avoid the target's implicit After=notifier conflicting with Hokum's ordering.
            After = [
              "graphical-session.target"
              "hokum.service"
            ];
            PartOf = [ "graphical-session.target" ];
          };
          Service = {
            ExecStart = "${agentDeck}/bin/agent-deck notify-daemon";
            Environment = "PATH=${lib.makeBinPath [ pkgs.tmux ]}:${config.home.profileDirectory}/bin:/run/current-system/sw/bin";
            Restart = "on-failure";
            RestartSec = 2;
          };
          Install.WantedBy = lib.optionals (config.systemd.user.services ? hokum) [
            "graphical-session.target"
          ];
        };

        xdg.dataFile."agent-deck/conductor/venv" = {
          source = bridgePython;
          force = true;
        };

        # Merge after Home Manager removes the old read-only symlink.
        home.activation.mergeAgentDeckConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
          run ${config.programs.agent-deck.mergeConfigPackage}/bin/agent-deck-merge-config \
            ${defaultConfig} ${configPath} ${legacyConfigPath}${
              lib.optionalString (telegramPath != null) " ${lib.escapeShellArg telegramPath}"
            }
        '';
      };
    };
}
