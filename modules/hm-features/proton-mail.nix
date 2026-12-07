{ self, ... }:
{
  perSystem =
    { pkgs, system, ... }:
    {
      packages = pkgs.lib.optionalAttrs (system == "x86_64-linux") {
        protonmail-bridge-mcp = pkgs.callPackage ../../packages/protonmail-bridge-mcp { };
      };
    };

  flake.nixosModules.protonMailCap765 =
    {
      lib,
      secretsEnabled ? true,
      ...
    }:
    let
      sopsFile = self + /secrets/proton-bridge-cap765.json;
      credentialsPath = "/run/secrets/proton-bridge-cap765";
    in
    lib.mkIf secretsEnabled {
      sops.secrets.proton-bridge-cap765 = lib.mkIf (builtins.pathExists sopsFile) {
        inherit sopsFile;
        format = "json";
        key = "";
        owner = "vir";
        mode = "0400";
        path = credentialsPath;
      };
      home-manager.users.vir.opencode.settings.mcp.servers.protonmail_bridge.environment.PROTON_BRIDGE_CREDENTIALS_FILE =
        credentialsPath;
    };

  flake.homeModules.protonMail =
    { lib, pkgs, ... }:
    let
      server = self.packages.${pkgs.stdenv.hostPlatform.system}.protonmail-bridge-mcp;
    in
    {
      key = "dotfiles-nix-proton-mail";
      imports = [ self.homeModules.ai ];
      home.packages = [
        server
        pkgs.protonmail-bridge
      ];
      home.file.".config/opencode/skills/proton-mail/SKILL.md".source = ./proton-mail/SKILL.md;
      xdg.dataFile = {
        "dbus-1/services/org.freedesktop.secrets.service".text = ''
          [D-BUS Service]
          Name=org.freedesktop.secrets
          Exec=${lib.getExe' pkgs.gnome-keyring "gnome-keyring-daemon"} --start --foreground --components=secrets
        '';
        "dbus-1/services/org.gnome.keyring.SystemPrompter.service".source =
          "${pkgs.gcr}/share/dbus-1/services/org.gnome.keyring.SystemPrompter.service";
      };
      systemd.user.services.protonmail-bridge = {
        Unit = {
          Description = "Proton Mail Bridge";
          StartLimitIntervalSec = 60;
          StartLimitBurst = 4;
        };
        Service = {
          Type = "exec";
          ExecStart = "${lib.getExe pkgs.protonmail-bridge} --noninteractive";
          Restart = "on-failure";
          RestartSec = "3s";
        };
      };
      opencode.settings.mcp.servers.protonmail_bridge = {
        type = "local";
        command = [ (lib.getExe server) ];
        timeout = {
          startup = 120000;
          execution = 120000;
        };
      };
    };
}
