{ self, inputs, ... }:
{
  flake.nixosModules.hermes =
    {
      config,
      lib,
      pkgs,
      secretsEnabled ? true,
      ...
    }:
    let
      agent = config.services.hermes-agent;
      providers = config.home-manager.users.${agent.user}.opencode.settings.providers;
      hermesHome = "${agent.stateDir}/.hermes";
      localProfileDir = "${hermesHome}/profiles/local";
      localProvider = name: provider: {
        inherit name;
        base_url = provider.settings.baseURL;
        api_key = "local-no-auth";
        # Probing the separate Pascal worker would evict the main router from the GPU.
        discover_models = false;
        models = lib.mapAttrs (_: model: {
          context_length = model.limit.context;
        }) provider.models;
      };
      localModels = localProvider "Local Models" providers.local-models;
      modelSockets = [
        "local-models-proxy.socket"
      ]
      ++ lib.optional (providers ? local-inkling) "local-inkling-proxy.socket";
      localModel = agent.settings.model;
      # mcp_servers and tools come from modules such as hermesM365Email, which
      # write them onto services.hermes-agent.settings. Include them so the
      # local profile keeps the same MCP servers across rebuilds.
      localProfileExtra = lib.filterAttrs (
        name: _: name == "mcp_servers" || name == "tools"
      ) agent.settings;
      localProfileConfig = (pkgs.formats.yaml { }).generate "hermes-local-config.yaml" (
        {
          inherit (agent.settings)
            custom_providers
            max_turns
            agent
            memory
            terminal
            toolsets
            ;
          model = localModel;
          fallback_model = [ ];
          fallback_providers = [ ];
          # Pin background calls too, rather than allowing their automatic cloud fallback.
          auxiliary =
            lib.genAttrs
              [
                "vision"
                "compression"
                "skills_hub"
                "approval"
                "review"
                "mcp"
                "title_generation"
                "memory_query_rewrite"
                "tts_audio_tags"
                "triage_specifier"
                "kanban_decomposer"
                "profile_describer"
                "goal_judge"
                "curator"
                "monitor"
                "background_review"
                "moa_reference"
                "moa_aggregator"
              ]
              (_: {
                provider = localModel.provider;
                model = localModel.default;
                inherit (localModels) base_url api_key;
              });
        }
        // localProfileExtra
      );
      localProfileEnv = pkgs.writeText "hermes-local.env" ''
        # No cloud credentials: this profile uses the machine's local-model proxy.
        OPENAI_BASE_URL=${localModels.base_url}
        OPENAI_API_KEY=${localModels.api_key}
      '';
    in
    {
      key = "dotfiles-nix-hermes";
      imports = [
        inputs.hermes-agent.nixosModules.default
        inputs.hermes-webui.nixosModules.default
        self.nixosModules.localModels
      ];

      config = lib.mkIf secretsEnabled {
        # Managed profile configuration; sessions and memory remain writable and separate.
        # Select with `hermes --profile local` without changing the default profile.
        systemd.tmpfiles.rules = [
          "d ${hermesHome}/profiles 2770 ${agent.user} ${agent.group} - -"
          "d ${localProfileDir} 2770 ${agent.user} ${agent.group} - -"
          "L+ ${localProfileDir}/config.yaml - - - - ${localProfileConfig}"
          "L+ ${localProfileDir}/.env - - - - ${localProfileEnv}"
        ]
        # Managed Hermes expects these directories to exist before loading a profile.
        ++ map (dir: "d ${localProfileDir}/${dir} 2770 ${agent.user} ${agent.group} - -") [
          "cron"
          "sessions"
          "logs"
          "memories"
        ];

        services.hermes-agent = {
          enable = true;
          package = inputs.hermes-agent.packages.${pkgs.stdenv.hostPlatform.system}.default;
          container.enable = false;
          addToSystemPackages = true;
          group = agent.user;
          createUser = false;
          extraPackages = config.home-manager.users.${agent.user}.home.packages;
          mcpServers.nixos = {
            command = lib.getExe inputs.mcp-nixos.packages.${pkgs.stdenv.hostPlatform.system}.default;
            env.MCP_NIXOS_TRANSPORT = "stdio";
          };
          environment = {
            API_SERVER_HOST = "127.0.0.1";
            API_SERVER_PORT = "8642";
          };
          settings = {
            toolsets = [ "all" ];
            platforms.api_server.enabled = true;
            # Activation merges into existing config.yaml, so explicitly retire the old listener.
            webapp.enabled = false;
            model = {
              provider = "custom:local-models";
              # WebUI checks the active model for the local endpoint's placeholder key.
              inherit (localModels) api_key;
              # Clear the old override. WebUI probes model.base_url even with discovery
              # disabled, which can stop Inkling. Named providers own the URLs instead.
              base_url = "";
              inherit (localModels.models.${localModel.default}) context_length;
            };
            custom_providers = [
              (localModels // { model = localModel.default; })
            ]
            ++ lib.optional (providers ? local-inkling) (localProvider "Local Inkling" providers.local-inkling);
            max_turns = 100;
            agent = {
              system_prompt = builtins.readFile ../hm-features/ai/nix-instructions.md;
              max_turns = 60;
              verbose = true;
              tool_use_enforcement = true;
              intent_ack_continuation = true;
            };
            memory = {
              memory_enabled = true;
              user_profile_enabled = true;
            };
            terminal = {
              backend = "local";
              timeout = 180;
            };
          };
        };

        services.hermes-webui = {
          enable = true;
          host = "127.0.0.1";
          inherit hermesHome;
          inherit (agent) user group;
          agent.package = agent.package;
          extraEnvironment = {
            HERMES_MANAGED = "true";
            HERMES_WEBUI_SERVER_CWD = agent.workingDirectory;
          };
        };

        # WebUI runs the Agent in-process, using the gateway's tools and managed profiles.
        systemd.services.hermes-webui = {
          inherit (config.systemd.services.hermes-agent) path restartTriggers;
          after = modelSockets;
          requires = modelSockets;
        };

        systemd.services.hermes-agent = {
          after = modelSockets;
          requires = modelSockets;
          environment.HOME = lib.mkForce "/home/${agent.user}";
          restartTriggers = [
            (pkgs.writeText "hermes-agent-gateway-config" (
              builtins.toJSON {
                inherit (agent) environment settings;
              }
            ))
          ];
          serviceConfig.TimeoutStopSec = 210;
        };
      };
    };

  flake.nixosModules.hermesCapcuDell =
    {
      config,
      lib,
      pkgs,
      secretsEnabled ? true,
      ...
    }:
    {
      imports = [ self.nixosModules.hermes ];

      environment.systemPackages = [
        inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.hermes-desktop
      ];

      sops.secrets."hermes-env-capcu" = lib.mkIf secretsEnabled {
        sopsFile = self + /secrets/hermes-dell.yaml;
        format = "yaml";
        owner = "capcu";
        group = "capcu";
        restartUnits = [
          "hermes-agent.service"
          "hermes-webui.service"
        ];
      };

      services.hermes-agent = lib.mkIf secretsEnabled {
        user = "capcu";
        settings.model.default = "qwen4-35b-a3b-abliterated";
        workingDirectory = "/home/capcu";
        environmentFiles = [ config.sops.secrets."hermes-env-capcu".path ];
      };
    };

  flake.nixosModules.hermesRogdesktop =
    {
      config,
      lib,
      secretsEnabled ? true,
      ...
    }:
    {
      imports = [ self.nixosModules.hermes ];

      sops.secrets."hermes-env" = lib.mkIf secretsEnabled {
        sopsFile = self + /secrets/hermes-rog.yaml;
        format = "yaml";
        owner = "vir";
        group = "vir";
        restartUnits = [
          "hermes-agent.service"
          "hermes-webui.service"
        ];
      };

      # Grok Bot's desktop OAuth callback uses localhost:8787.
      services.hermes-webui.port = lib.mkIf secretsEnabled 8788;

      services.hermes-agent = lib.mkIf secretsEnabled {
        user = "vir";
        settings.model.default = "qwen3.5-9b-abliterated";
        workingDirectory = "/home/vir/git-repos";
        environmentFiles = [ config.sops.secrets."hermes-env".path ];
        settings.terminal.cwd = "/home/vir/git-repos";
      };
    };
}
