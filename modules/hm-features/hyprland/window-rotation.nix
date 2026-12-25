{ self, ... }:
{
  flake.homeModules.hyprlandWindowRotation =
    {
      lib,
      osConfig,
      pkgs,
      ...
    }:
    let
      plugin = pkgs.callPackage ../../../packages/hypr-window-rotate.nix {
        inherit ((import ../../../.tack { inherit pkgs; })._patched) hypr-window-rotate-src;
        hyprland = osConfig.programs.hyprland.package;
      };
    in
    {
      imports = [ self.homeModules.hyprland ];

      # Hyprland's function hooks are available on x86-64 only.
      wayland.windowManager.hyprland.extraConfig = lib.mkIf pkgs.stdenv.hostPlatform.isx86_64 (
        lib.mkBefore ''
          hl.plugin.load("${plugin}/lib/hyprland/plugins/hypr-window-rotate.so")
          hl.bind("SUPER + ALT + R", function()
              if hl.get_active_window() then
                  hl.plugin.window_rotate.rotate("cw")
              end
          end, { description = "Rotate window 90° clockwise" })
        ''
      );
    };
}
