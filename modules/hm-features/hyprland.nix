{ inputs, self, ... }:
{
  flake.homeModules.hyprland =
    {
      lib,
      pkgs,
      nixvim,
      system,
      osConfig,
      config,
      ...
    }:
    let
      hyprmon = pkgs.hyprmon.overrideAttrs (old: {
        # Keep the release's pinned dependencies; backport only Lua support and tests.
        postPatch = (old.postPatch or "") + ''
          cp ${inputs.hyprmon-src}/hyprland.go hyprland.go
          cp ${inputs.hyprmon-src}/hyprland_test.go hyprland_test.go
        '';
      });
      hyprmonLauncher = pkgs.writeShellScriptBin "hyprmon" ''
        # HyprMon writes its entrypoint even when the include is already present.
        export HYPRLAND_CONFIG=${lib.escapeShellArg "${config.xdg.configHome}/hypr/hyprmon-config.lua"}
        exec ${lib.getExe hyprmon} "$@"
      '';
      hyprwhichkey = pkgs.callPackage ../../packages/hyprwhichkey.nix {
        inherit (inputs) hyprwhichkey-src;
      };
      desktopAction = pkgs.writeShellApplication {
        name = "hypr-desktop-action";
        runtimeInputs = with pkgs; [
          astal.io
          coreutils
          gopass
          grim
          jq
          libnotify
          osConfig.programs.hyprland.package
          procps
          fuzzel
          satty
          slurp
          systemd
          tesseract
          uwsm
          wl-clipboard
          wtype
          ydotool
        ];
        text = ''
          fuzzel_cached() {
            local cache_name="$1"
            shift
            local cache_dir="''${XDG_CACHE_HOME:-$HOME/.cache}"
            mkdir -p "$cache_dir"
            # Menu labels may include credential names; keep newly written caches private.
            (umask 077; exec fuzzel --match-mode=fzf --cache="$cache_dir/fuzzel-$cache_name" "$@")
          }

          fuzzel_menu() {
            local cache_name="$1"
            shift
            fuzzel_cached "$cache_name" --dmenu "$@"
          }

          ${builtins.readFile ./hyprland/type-credential.sh}

          case "''${1:-}" in
            apps)
              fuzzel_cached apps
              ;;
            menu)
              shift
              fuzzel_menu "$@"
              ;;
            workspaces)
              shift
              workspace="$(
                {
                  printf '%s\n' "$@"
                  hyprctl -j workspaces | jq -r '.[] | select(.id >= 0) | .name'
                } | sort -u | fuzzel_menu workspaces --only-match --prompt 'Switch workspace… '
              )" || exit 0
              [ -n "$workspace" ] || exit 0
              target="$(jq -cn --arg workspace "name:$workspace" '$workspace')"
              exec hyprctl eval "hl.dispatch(hl.dsp.focus({ workspace = $target }))"
              ;;
            bindings)
              shift
              exec astal -i hyprwhichkey "$@"
              ;;
            command-palette)
              # Read live bindings, including user.lua and Lua-defined submaps.
              actions="$(hyprctl -j binds | jq -f ${./hyprland/binding-actions.jq})"
              selection="$(printf '%s' "$actions" | jq -r '.[].label' |
                fuzzel_menu binding-actions --only-match --prompt 'Desktop action… ')" || exit 0
              [ -n "$selection" ] || exit 0
              action="$(printf '%s' "$actions" | jq -c --arg label "$selection" '.[] | select(.label == $label)')"
              id="$(printf '%s' "$action" | jq -r '.arg')"
              if [ "$id" = type-clipboard ]; then
                # Let fuzzel release keyboard focus before sending keystrokes.
                sleep 0.2
                wl-paste --type text --no-newline | ydotool type --file=-
                exit $?
              fi
              [[ "$id" =~ ^[0-9]+$ ]] || exit 1
              description="$(printf '%s' "$action" | jq '.description')"
              # Dispatch the original callback, not a simulated keypress.
              exec hyprctl eval "dotfiles_run_binding('$id', $description)"
              ;;
            run)
              # List executable files from the session PATH, not Bash builtins.
              IFS=: read -r -a path_dirs <<< "$PATH"
              shopt -s nullglob dotglob
              command="$(
                for directory in "''${path_dirs[@]}"; do
                  for program in "''${directory:-.}"/*; do
                    if [ -f "$program" ] && [ -x "$program" ]; then
                      printf '%s\n' "''${program##*/}"
                    fi
                  done
                done | sort -u | fuzzel_menu commands --prompt 'Run command… '
              )" || exit 0
              [ -n "$command" ] || exit 0
              exec uwsm app -- ${lib.getExe pkgs.bash} -c "$command"
              ;;
            palette)
              action="$(printf '%s\n' 'Lock screen' 'Log out' 'Suspend' 'Reboot' 'Power off' | fuzzel_menu system --only-match --prompt 'System actions… ')" || exit 0
              case "$action" in
                'Lock screen') exec loginctl lock-session ;;
                'Log out') exec hypr-desktop-action logout palette ;;
                'Suspend') exec systemctl suspend ;;
                'Reboot'|'Power off')
                  answer="$(printf '%s\n' 'Cancel' "$action" | fuzzel_menu "confirm-power-$action" --only-match --select Cancel --prompt "$action? ")" || exit 0
                  [ "$answer" = "$action" ] || exit 0
                  if [ "$action" = Reboot ]; then
                    exec systemctl reboot
                  else
                    exec systemctl poweroff
                  fi
                  ;;
              esac
              ;;
            touchpad-toggle)
              devices="$(hyprctl -j devices |
                jq -r '[.mice[] | select(.name | test("touchpad"; "i")) | .name | @json] | join(",")')"
              exec hyprctl eval "dotfiles_toggle_touchpad($devices)"
              ;;
            password|username|otp)
              # Capture the target before fuzzel takes focus so remote-desktop
              # applications get extra typing delay.
              target_class="$(hyprctl -j activewindow | jq -r '.class // ""')"
              entry="$(gopass ls --flat | sort | fuzzel_menu "credentials-$1" --only-match --prompt 'Select credential… ')" || exit 0
              [ -n "$entry" ] || exit 0
              case "$1" in
                password) value="$(gopass show -o "$entry")" ;;
                username) value="''${entry##*/}" ;;
                otp) value="$(gopass otp -o "$entry")" ;;
              esac
              printf '%s' "$value" | type_credential "$target_class"
              ;;
            type-credential)
              type_credential "''${2:-}"
              ;;
            screenshot-edit)
              grim -l 0 - | satty --filename - --copy-command wl-copy
              ;;
            screenshot|ocr)
              geometry="$(slurp)" || exit 0
              if [ "$1" = ocr ]; then
                grim -g "$geometry" - | tesseract stdin stdout | wl-copy
              else
                screenshot="$(mktemp "/tmp/screenshot-$(date +%Y-%m-%d_%H-%M-%S)-XXXXXX.png")"
                grim -g "$geometry" "$screenshot"
                wl-copy --type image/png < "$screenshot"
                action="$(notify-send --app-name 'Screenshot' --action='copy-path=Copy path' \
                  'Screenshot saved' "$screenshot")" || exit 0
                if [ "$action" = copy-path ]; then
                  printf '%s' "$screenshot" | wl-copy --type text/plain
                fi
              fi
              ;;
            kill-user|kill-root)
              if [ "$1" = kill-root ]; then
                process="$(ps -e -o comm= | sort -u | fuzzel_menu processes-root --only-match --prompt 'Stop process (root)… ')" || exit 0
                [ -n "$process" ] || exit 0
                if ! error="$(/run/wrappers/bin/sudo -n -- ${lib.getExe' pkgs.procps "pkill"} -x -- "$process" 2>&1)"; then
                  notify-send --urgency=critical 'Could not stop process' "''${error:-No matching process remains, or it could not be signalled.}"
                  exit 1
                fi
              else
                process="$(ps -u "$USER" -o comm= | sort -u | fuzzel_menu processes --only-match --prompt 'Stop process… ')" || exit 0
                [ -n "$process" ] || exit 0
                exec pkill -x -- "$process"
              fi
              ;;
            logout)
              answer="$(printf 'Cancel\nLog out\n' | fuzzel_menu "confirm-logout-''${2:-binding}" --only-match --select Cancel --prompt 'Exit Hyprland? ')" || exit 0
              if [ "$answer" = 'Log out' ]; then
                if uwsm check is-active hyprland; then
                  exec uwsm stop
                else
                  exec hyprctl eval 'hl.dispatch(hl.dsp.exit())'
                fi
              fi
              ;;
            *) echo "Unknown desktop action: ''${1:-}" >&2; exit 1 ;;
          esac
        '';
      };
    in
    {
      # Deduplicate direct imports and prerequisites such as obs-zoom.
      key = "dotfiles-nix-hyprland";

      imports = [
        ./hyprland/_settings.nix
        self.homeModules.hokum
      ];

      options.hyprland.vmWorkspaceName = lib.mkOption {
        type = lib.types.str;
        default = "VMs";
        description = "Name of the workspace for virtual machines and Steam.";
      };

      options.wayvnc.port = lib.mkOption {
        type = lib.types.port;
        default = 5903;
        description = "Local VNC port for this user's Hyprland session.";
      };

      options.wayvnc.renderCursor = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Render the remote cursor into captured frames instead of relying on client-side cursor images.";
      };

      config = {
        wayland.systemd.target = "graphical-session.target";

        programs.zsh.shellAliases.start-hyprland = "uwsm start hyprland.desktop";

        # All desktop users share the same UWSM-managed Wayland session.
        home.packages = with pkgs; [
          desktopAction
          hyprwhichkey
          quickshell
          grim
          slurp
          wl-clipboard
          swaybg
          networkmanagerapplet
          hyprmonLauncher
          wtype
          wdisplays
          waypipe
          wayvnc
          (writeShellApplication {
            name = "xdg-open";
            runtimeInputs = [ systemd ];
            text = ''
              # Restore the current UWSM session for detached tmux/agent shells.
              # Never guess :0: XWayland's display number is session-specific.
              if [ -z "''${DISPLAY:-}" ] && [ -z "''${WAYLAND_DISPLAY:-}" ]; then
                while IFS= read -r variable; do
                  case "$variable" in
                    DISPLAY=*|WAYLAND_DISPLAY=*|XDG_CURRENT_DESKTOP=*|XDG_SESSION_TYPE=*|DBUS_SESSION_BUS_ADDRESS=*)
                      export "''${variable?}"
                      ;;
                  esac
                done < <(systemctl --user show-environment)
              fi
              exec ${lib.getExe' pkgs.xdg-utils "xdg-open"} "$@"
            '';
          })
          (writeShellScriptBin "hypr-neovide" ''
            exec ${lib.getExe pkgs.neovide} --neovim-bin ${lib.getExe nixvim.packages.${system}.default} "$@"
          '')
        ];

        xdg.configFile."hypr/user.lua".text = lib.mkDefault "";
        xdg.configFile."hypr/hyprwhichkey-held.lua".source =
          "${inputs.hyprwhichkey-src}/examples/hyprwhichkey-held.lua";
        xdg.configFile."hypr/hyprland.lua".text = lib.mkBefore (
          builtins.readFile ./hyprland/command-palette.lua
        );
        home.pointerCursor = {
          package = pkgs.adwaita-icon-theme;
          name = "Adwaita";
          size = 24;
          gtk.enable = true;
          x11.enable = true;
        };
        # UWSM imports these before starting graphical-session.target and portals.
        xdg.configFile."uwsm/env-hyprland".text = ''
          # Don't carry terminal pinentry settings into apps launched from the desktop.
          unset GPG_TTY PINENTRY_USER_DATA
          export NIXOS_OZONE_WL=1
          export XCURSOR_THEME=Adwaita
          export XCURSOR_SIZE=24
        '';

        # Distinct ports allow different users' sessions to coexist on one host.
        # Hosts can override this default to preserve an existing tunnel endpoint.
        xdg.configFile."wayvnc/config".text = lib.mkDefault ''
          address=127.0.0.1 ::1
          port=${toString config.wayvnc.port}
          enable_auth=false
        '';
        systemd.user.services.wayvnc = {
          Unit = {
            Description = "Share the Hyprland desktop over localhost-only VNC";
            After = [ "graphical-session.target" ];
            PartOf = [ "graphical-session.target" ];
            ConditionEnvironment = "WAYLAND_DISPLAY";
            # The SDDM greeter can own the port for several seconds after login.
            # Keep retrying even if startup/hotplug failures exceed systemd's limit.
            StartLimitIntervalSec = 0;
          };
          Service = {
            ExecStart = "${lib.getExe pkgs.wayvnc} --desktop --disable-resizing${lib.optionalString config.wayvnc.renderCursor " --render-cursor"} --config ${config.xdg.configHome}/wayvnc/config";
            Restart = "always";
            RestartSec = 2;
          };
          Install.WantedBy = [ "graphical-session.target" ];
        };
        systemd.user.services.hyprwhichkey = {
          Unit = {
            Description = "Which-key binding overlay for Hyprland";
            After = [ "graphical-session.target" ];
            PartOf = [ "graphical-session.target" ];
            ConditionEnvironment = "WAYLAND_DISPLAY";
          };
          Service = {
            ExecStart = lib.getExe hyprwhichkey;
            Restart = "on-failure";
            RestartSec = 2;
          };
          Install.WantedBy = [ "graphical-session.target" ];
        };

        services.hyprpolkitagent.enable = true;
        services.hypridle = {
          enable = true;
          systemdTarget = "graphical-session.target";
          settings.general = {
            lock_cmd = "${lib.getExe pkgs.quickshell} --path ${config.xdg.configHome}/quickshell/lock --no-duplicate";
            before_sleep_cmd = "loginctl lock-session";
          };
        };
        xdg.configFile."quickshell/lock/shell.qml".source = ./hyprland/lock.qml;
        programs.hyprlock = {
          enable = true;
          settings = {
            background = {
              monitor = "";
              color = "rgba(000000ff)";
            };
            input-field = {
              monitor = "";
              size = "300, 50";
              position = "0, 0";
              halign = "center";
              valign = "center";
            };
          };
        };

        programs.waybar = {
          enable = true;
          systemd.enable = true;
          systemd.targets = [ "graphical-session.target" ];
          settings.mainBar = {
            layer = "top";
            position = "bottom";
            height = 26;
            on-sigusr1 = "hide";
            on-sigusr2 = "show";
            modules-left = [
              # Waybar 0.15's Hyprland module sends legacy dispatch commands in Lua sessions.
              "ext/workspaces"
              "hyprland/submap"
            ];
            modules-center = [ "hyprland/window" ];
            modules-right = [
              "custom/keyboard"
              "network"
              "disk"
              "battery"
              "memory"
              "pulseaudio"
              "clock"
              "tray"
            ];
            "ext/workspaces" = {
              format = "{name}";
              all-outputs = false;
              on-click = "activate";
            };
            "hyprland/window" = {
              align = 0.5;
              format = "{title}";
              max-length = 80;
              separate-outputs = true;
            };
            "custom/keyboard" = {
              format = "⌨";
              tooltip-format = "Toggle keyboard shortcuts (Mod+F1)";
              on-click = "hypr-desktop-action bindings";
            };
            network = {
              format-wifi = "W: {essid} ({signalStrength}%) {ipaddr}";
              format-ethernet = "E: {ipaddr}";
              format-disconnected = "Network: down";
            };
            disk.format = "{free}";
            battery.format = "BAT: {capacity}% {time}";
            memory.format = "Tax Fraud Docs: {used:0.1f} GiB";
            pulseaudio.format = "VOL: {volume}%";
            clock = {
              format = "{:%Y-%m-%d %H:%M:%S}";
              interval = 1;
            };
          };
          style = ''
            * { font-family: "DejaVu Sans Mono"; font-size: 14px; }
            window#waybar { background: #222222; color: #ffffff; }
            #workspaces button { color: #ffffff; padding: 0 8px; border-radius: 0; }
            #workspaces button.active { background: #285577; }
            #custom-keyboard, #network, #disk, #battery, #memory, #pulseaudio, #clock, #tray, #submap, #window { padding: 0 8px; }
          '';
        };
      };
    };
}
