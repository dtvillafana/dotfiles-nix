{ self, ... }:
let
  mkBraveForward =
    { user, host }:
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      name = "brave-${user}";
      braveConfig = "${config.xdg.configHome}/BraveSoftware";
      remoteLaunch = ''
        config_home="''${CHROME_CONFIG_HOME:-''${XDG_CONFIG_HOME:-$HOME/.config}}"
        profile="''${CHROME_USER_DATA_DIR:-$config_home/BraveSoftware/Brave-Browser}"
        lock=$(readlink -- "$profile/SingletonLock" || true)
        profile_args=()

        # Chromium's lock points to HOST-PID. Let Brave recover a stale local lock.
        if [[ $lock =~ ^(.+)-([1-9][0-9]*)$ ]] &&
           { [[ ''${BASH_REMATCH[1]} != "$(hostname)" ]] || kill -0 "''${BASH_REMATCH[2]}" 2>/dev/null; }; then
          profile_args=(--user-data-dir="$config_home/BraveSoftware/Brave-Browser-Waypipe")
        fi

        # Isolate D-Bus and use GTK's in-process picker so dialogs use Waypipe.
        exec dbus-run-session -- env GTK_USE_PORTAL=0 brave --disable-gpu "''${profile_args[@]}"
      '';
      # Quote the script for both the local launcher and SSH's remote shell.
      launch = pkgs.writeShellScript "${name}-launch" ''
        exec ${lib.getExe pkgs.waypipe} --no-gpu --ssh-bin ${pkgs.openssh}/bin/ssh \
          ssh -o BatchMode=yes -o ConnectTimeout=10 -o ServerAliveInterval=15 -o ServerAliveCountMax=3 \
          ${user}@${host} bash -c ${lib.escapeShellArg (lib.escapeShellArg remoteLaunch)}
      '';
      toggle = pkgs.writeShellApplication {
        inherit name;
        runtimeInputs = [ pkgs.systemd ];
        text = ''
          if systemctl --user is-active --quiet ${name}.service; then
            systemctl --user stop ${name}.service
            echo "Stopped Brave forwarding from ${host}."
          else
            : "''${WAYLAND_DISPLAY:?Run ${name} from your Wayland desktop session.}"
            systemctl --user import-environment WAYLAND_DISPLAY
            if [[ -n "''${SSH_AUTH_SOCK:-}" ]]; then
              systemctl --user import-environment SSH_AUTH_SOCK
            fi
            systemctl --user start ${name}.service
            echo "Requested Brave forwarding from ${host}."
          fi
        '';
      };
    in
    {
      # Brave reads external extension manifests from the selected data directory.
      home.file = lib.mkIf config.programs.brave.enable (
        lib.listToAttrs (
          map (
            { id, ... }:
            lib.nameValuePair "${braveConfig}/Brave-Browser-Waypipe/External Extensions/${id}.json" {
              source = config.home.file."${braveConfig}/Brave-Browser/External Extensions/${id}.json".source;
            }
          ) config.programs.brave.extensions
        )
      );

      home.packages = [ toggle ];
      programs.zsh.shellAliases.${name} = lib.getExe toggle;

      # No WantedBy: this session starts only through the toggle.
      systemd.user.services.${name} = {
        Unit = {
          Description = "Brave on ${host} over Waypipe";
          PartOf = [ "graphical-session.target" ];
          After = [ "graphical-session.target" ];
        };
        Service = {
          ExecStart = "${launch}";
          TimeoutStopSec = 15;
        };
      };
    };
in
{
  flake.homeModules = {
    braveCapcu = mkBraveForward {
      user = "capcu";
      host = "capcudell.capcu.org";
    };
    braveVir = mkBraveForward {
      user = "vir";
      host = "rogdesktop";
    };
  };

  flake.nixosModules.braveCapcu = {
    home-manager.users.capcu.imports = [ self.homeModules.braveCapcu ];
  };
}
