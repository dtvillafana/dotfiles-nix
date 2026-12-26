{ self, inputs, ... }:
{
  flake.nixosModules.virHome =
    {
      system,
      llm-agents,
      lib,
      nixvim,
      pkgs,
      config,
      secretsEnabled ? true,
      ...
    }:
    let
      mkSharedSecret = key: {
        inherit key;
        owner = "vir";
        group = "git-secrets";
        mode = "0440";
      };
      mkPrivateSecret = key: {
        inherit key;
        owner = "vir";
        group = "vir";
        mode = "0400";
      };
      gitCredentials = {
        "github.com" = {
          username = "dtvillafana";
          secret = "git_github_vir";
        };
        "gitlab.com" = {
          username = "dvillafanaiv";
          secret = "git_gitlab_pat_vir";
        };
        "codeberg.org" = {
          username = "dvillafanaiv";
          secret = "git_codeberg_vir";
        };
        "git.dvilla.me" = {
          username = "david";
          secret = "git_dvilla_vir";
        };
      };
    in
    {
      imports = [
        self.nixosModules.hyprlandDesktop
        self.nixosModules.agent-deck-telegram-vir
      ];

      hardware.graphics = {
        enable = true;
        enable32Bit = true;
      };
      hardware.steam-hardware.enable = true;

      home-manager.useGlobalPkgs = true;
      home-manager.useUserPackages = true;
      home-manager.backupFileExtension = "hm-bak";
      home-manager.extraSpecialArgs = {
        inherit
          llm-agents
          nixvim
          secretsEnabled
          system
          ;
      };
      users.users.vir = {
        isNormalUser = true;
        description = "vir";
        extraGroups = [
          config.programs.ydotool.group
          "networkmanager"
          "wheel"
          "dialout"
          "tty"
        ];
        packages = with pkgs; [
          git
          neovim
          curl
          sqlitebrowser
          discord
        ];
        shell = pkgs.zsh;
      };
      users.groups.vir = { };
      users.groups.git-secrets.members = [ "vir" ];

      sops.age.sshKeyPaths = lib.mkIf secretsEnabled [ "/home/vir/.ssh/id_ed25519" ];

      sops.secrets = lib.mkIf secretsEnabled {
        git_github_vir = mkSharedSecret "git_github";
        git_codeberg_vir = mkSharedSecret "git_codeberg";
        git_gitlab_vir = mkSharedSecret "git_gitlab";
        git_gitlab_pat_vir = mkSharedSecret "git_gitlab_pat";
        git_dvilla_vir = mkSharedSecret "git_dvilla";
        git_vps_vir = mkPrivateSecret "git_vps";
        ssh_nix_key_vir = mkPrivateSecret "ssh_nix_key";
      };

      sops.templates = lib.mkIf secretsEnabled {
        "git-credentials-vir" = {
          content = lib.concatStrings (
            lib.mapAttrsToList (
              host: { username, secret }: "https://${username}:${config.sops.placeholder.${secret}}@${host}\n"
            ) gitCredentials
          );
          owner = "vir";
          mode = "0400";
        };
      };

      home-manager.users.vir =
        { pkgs, ... }:
        let
          readOnlyCredentialStore = import ../hm-features/_git-read-only-credential-store.nix {
            inherit lib pkgs;
          };
          grok-bot = pkgs.callPackage ../../packages/grok-bot.nix {
            source = inputs._meta.grok-bot-appimage;
          };
        in
        {
          imports = [
            inputs.nix-index-database.homeModules.nix-index
            self.homeModules.hyprland
            self.homeModules.hyprlandWindowRotation
            self.homeModules.browsers
            self.homeModules.braveVir
            self.homeModules.zathura
            self.homeModules.remmina
            self.homeModules.terminal
            self.homeModules.monitors
            self.homeModules.obs-zoom
            self.homeModules.launcher
            self.homeModules.git
            self.homeModules.lazygit
            self.homeModules.ai
            self.homeModules.protonMail
            self.homeModules.hex
            self.homeModules.agent-deck
            self.homeModules.grok-pair
            self.homeModules.tmux
            self.homeModules.zsh
          ]
          ++ lib.optionals secretsEnabled [
            self.homeModules.ssh
            self.homeModules.git-repos-personal
            self.homeModules.git-repos-all
          ];

          home.username = "vir";
          home.homeDirectory = "/home/vir";

          programs.git.settings.credential = lib.mkIf secretsEnabled (
            lib.mapAttrs' (
              host: _:
              lib.nameValuePair "https://${host}" {
                helper = readOnlyCredentialStore config.sops.templates."git-credentials-vir".path;
              }
            ) gitCredentials
          );

          hyprland.vmWorkspaceName = "Games";
          wayvnc.port = lib.mkDefault 5902;
          # Reachable from the network where the host firewall allows it.
          opencode.service = {
            hostname = "0.0.0.0";
            port = 4096;
          };

          home.packages = with pkgs; [
            (btop.override { cudaSupport = true; })
            age
            ast-grep
            audacity
            ayugram-desktop
            bc
            blueman
            brightnessctl
            bun
            config.programs.steam.package
            config.programs.steam.package.run
            fd
            fzf
            git
            gopass
            grok-bot
            heroic
            jq
            krita
            networkmanager
            networkmanagerapplet
            nixfmt-tree
            nvtopPackages.full
            pass
            pwgen-secure
            python313
            ripgrep
            ripgrep-all
            satty
            scli
            self.packages.${system}.scriberr
            signal-cli
            signal-desktop
            sops
            sshfs
            vlc
            wireguard-tools
            xournalpp
            zbar
            zenity
            zip
          ];

          home.sessionPath = [
            "$HOME/.nix-profile/bin"
            "/etc/profiles/per-user/vir/bin"
            "/run/wrappers/bin"
            "/run/current-system/sw/bin"
          ];

          home.sessionVariables = {
            HERMES_HOME = "/var/lib/hermes/.hermes";
          };

          programs.home-manager.enable = true;

          home.file = {
            ".ssh/id_ecdsa.pub".text =
              "ecdsa-sha2-nistp521 AAAAE2VjZHNhLXNoYTItbmlzdHA1MjEAAAAIbmlzdHA1MjEAAACFBAG8NzNAYDdt66g3YlH9/JpemTq87v5auOVQMJ128U78Kwyc9Dq8vYELxpglHWg4ILwmNp8mgAC9tDnmNI24PY1RgQG7Mq2cIciPPf8B8ebR3v0nMi5KHRR5cCf7FXpPqbPMAuqzz748gnCkpGypdquz2Psywxe02b/jwLDNrhoKORmJiA== vir@nixos";
            ".local/share/gopass/stores/.keep" = {
              source = builtins.toFile "keep" "";
            };
            ".config/containers/policy.json".text = ''
              {
                  "default": [
                      {
                          "type": "insecureAcceptAnything"
                      }
                  ]
              }
            '';
          };

          home.stateVersion = "25.11";
        };
    };
}
