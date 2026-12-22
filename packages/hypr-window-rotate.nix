{
  lib,
  hyprlandPlugins,
  hyprland,
  hypr-window-rotate-src,
}:
hyprlandPlugins.mkHyprlandPlugin {
  pluginName = "hypr-window-rotate";
  version = "0.1.0";
  src = hypr-window-rotate-src;
  inherit hyprland;

  patches = [ ../modules/hm-features/hyprland/window-rotate-0.55.patch ];
  makeFlags = [
    "PREFIX=$(out)"
    "LUA_PC=lua-5.5"
  ];

  meta = {
    description = "Rotate individual Hyprland windows in 90 degree steps";
    homepage = "https://github.com/dox187/hypr-window-rotate";
    license = lib.licenses.bsd3;
    platforms = [ "x86_64-linux" ];
  };
}
