{
  lib,
  ags,
  astal,
  hyprwhichkey-src,
}:

ags.bundle {
  pname = "hyprwhichkey";
  version = "0-unstable-2026-12-31";
  src = hyprwhichkey-src;
  entry = "src/app.ts";
  dependencies = [ astal.hyprland ];

  meta = {
    description = "Which-key binding overlay for Hyprland";
    homepage = "https://github.com/dtvillafana/hyprwhichkey/tree/held-modifier-filter";
    license = lib.licenses.mit;
    mainProgram = "hyprwhichkey";
    platforms = lib.platforms.linux;
  };
}
