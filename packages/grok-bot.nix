{
  lib,
  appimageTools,
  fetchurl,
  source,
}:

let
  pname = "grok-bot";
  version = "1.15.1";
  appDir = appimageTools.extract {
    inherit pname version;
    src = fetchurl {
      inherit (source) url sha256;
    };
  };
in
appimageTools.wrapAppImage {
  inherit pname version;
  src = appDir;

  extraInstallCommands = ''
    install -Dm644 ${appDir}/grok-bot.desktop "$out/share/applications/grok-bot.desktop"
    substituteInPlace "$out/share/applications/grok-bot.desktop" \
      --replace-fail "Exec=AppRun --no-sandbox" "Exec=$out/bin/grok-bot"
    cp -r ${appDir}/usr/share/icons "$out/share/"
  '';

  meta = {
    description = "Grok Bot desktop agent";
    license = lib.licenses.unfree;
    mainProgram = pname;
    platforms = [ "x86_64-linux" ];
  };
}
