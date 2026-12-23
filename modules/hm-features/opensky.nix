{ inputs, self, ... }:
{
  perSystem =
    { pkgs, system, ... }:
    {
      packages = pkgs.lib.optionalAttrs (system == "x86_64-linux") {
        opensky = pkgs.callPackage ../../packages/opensky.nix {
          inherit (inputs) opensky-src opensky-whisper-base;
          inherit (inputs.llm-agents.packages.${system}) codex;
        };
      };
    };

  flake.homeModules.opensky =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      opensky = self.packages.${pkgs.stdenv.hostPlatform.system}.opensky;
      open = lib.getExe opensky;
    in
    {
      key = "dotfiles-nix-opensky";
      home.packages = [ opensky ];

      # Let the compositor handle shortcuts even when a native Wayland app has focus.
      xdg.configFile."hypr/user.lua".text = lib.mkIf config.wayland.windowManager.hyprland.enable ''
        hl.bind("SUPER + ALT + O", hl.dsp.exec_cmd("${open}"), {
          description = "Open Opensky",
        })
        hl.bind("SUPER + ALT + Escape", hl.dsp.exec_cmd("${open} --stop"), {
          description = "Stop Opensky",
        })

        hl.window_rule({
          name = "opensky-bar",
          match = { title = "^Opensky$" },
          float = true,
          pin = true,
          move = { "monitor_w * 0.5 - window_w * 0.5", 40 },
        })
        hl.window_rule({
          name = "opensky-annotations",
          match = { title = "^Opensky Overlay$" },
          float = true,
          no_focus = true,
          no_initial_focus = true,
          move = { 0, 0 },
          size = { "monitor_w", "monitor_h" },
        })
      '';
    };
}
