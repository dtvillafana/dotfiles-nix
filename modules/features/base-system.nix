{ self, ... }:
{
  flake.nixosModules.baseSystem =
    {
      config,
      lib,
      nodename,
      pkgs,
      ...
    }:
    let
      defaultPinentry = config.programs.gnupg.agent.pinentryPackage;
      pinentry = pkgs.writeShellScript "pinentry-auto" ''
        if [ "$PINENTRY_USER_DATA" = USE_TTY=1 ]; then
          exec ${lib.getExe pkgs.pinentry-tty} "$@"
        fi
        exec ${lib.getExe defaultPinentry} "$@"
      '';
    in
    {
      networking.hostName = nodename;
      time.timeZone = "America/North_Dakota/New_Salem";
      i18n.defaultLocale = "en_US.UTF-8";
      i18n.extraLocaleSettings = {
        LC_ADDRESS = "en_US.UTF-8";
        LC_IDENTIFICATION = "en_US.UTF-8";
        LC_MEASUREMENT = "en_US.UTF-8";
        LC_MONETARY = "en_US.UTF-8";
        LC_NAME = "en_US.UTF-8";
        LC_NUMERIC = "en_US.UTF-8";
        LC_PAPER = "en_US.UTF-8";
        LC_TELEPHONE = "en_US.UTF-8";
        LC_TIME = "en_US.UTF-8";
      };

      documentation.nixos.enable = false;
      home-manager.sharedModules = [
        {
          manual.manpages.enable = false;
          manual.json.enable = false;
        }
      ];

      security.sudo.wheelNeedsPassword = false;
      programs.nix-ld.enable = true;
      programs.gnupg.agent = {
        enable = true;
        enableSSHSupport = true;
        settings = lib.mkIf (defaultPinentry != null) {
          # Wrap the selected backend without replacing the package or its D-Bus integration.
          pinentry-program = lib.mkOverride 90 "${pinentry}";
        };
      };
      environment.interactiveShellInit = ''
        # GnuPG forwards this to pinentry, along with GPG_TTY set by NixOS.
        if [ -t 0 ]; then
          export PINENTRY_USER_DATA=USE_TTY=1
        fi
      '';
      environment.shellInit = ''
        # Also cover non-interactive commands run with ssh -t.
        if [ -n "''${SSH_TTY-}" ] && [ -t 0 ]; then
          export GPG_TTY="$(tty)"
          export PINENTRY_USER_DATA=USE_TTY=1
        fi
      '';
      programs.zsh.enable = true;
      services.openssh.enable = true;

      environment.systemPackages = with pkgs; [
        curl
        self.packages.${pkgs.stdenv.hostPlatform.system}.excise
        file
        gh
        git
        git-agecrypt
        gnupg
        neovim
        pinentry-tty
        ssh-to-age
        unzip
        wget
      ];

      system.stateVersion = "24.11";
    };
}
