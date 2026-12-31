{
  lib,
  buildNpmPackage,
  codex,
  copyDesktopItems,
  coreutils,
  electron_45,
  ffmpeg,
  grim,
  makeDesktopItem,
  makeWrapper,
  nodejs,
  opensky-src,
  opensky-whisper-base,
  util-linux,
  whisper-cpp-vulkan,
  wl-clipboard,
  wlrctl,
  wtype,
  xdg-utils,
  xdotool,
}:

let
  manifest = builtins.fromJSON (builtins.readFile "${opensky-src}/package.json");
  desktopTools = lib.makeBinPath [
    codex
    grim
    util-linux
    wl-clipboard
    wlrctl
    wtype
    xdg-utils
    xdotool
  ];
in
buildNpmPackage {
  pname = "opensky";
  inherit (manifest) version;
  src = opensky-src;
  npmDepsHash = "sha256-n9GawFbwVvXqS62jjpycZNQuPStOQHiID1TzdQw86dY=";
  npmInstallFlags = [ "--omit=dev" ];
  npmRebuildFlags = [ "--ignore-scripts" ];
  dontNpmBuild = true;

  # Use Opensky's packaged server lifecycle on Linux. Only the primary Electron
  # instance starts it, waits for readiness, retries on failure and owns cleanup.
  postPatch = ''
    # Name the main process for pkill -x OpenSky, independently of its WM class.
    substituteInPlace app/main.js \
      --replace-fail 'const linux = process.platform === "linux";' \
        'const linux = process.platform === "linux";
        process.title = "OpenSky";' \
      --replace-fail 'packagedPrograms("whisper")' 'process.env.OPENSKY_WHISPER_DIR' \
      --replace-fail 'packagedWhisper();' 'packagedWhisper();
        whisper?.start().catch(() => console.warn("Opensky: Whisper startup failed."));' \
      --replace-fail 'if (argv.includes("--stop")) {
            stop();
            if (!bar.isDestroyed()) bar.hide();
          }' 'if (argv.includes("--stop")) {
            app.quit();
          }'

    # Nix supplies one Vulkan server, not the upstream pair of x64 binaries.
    # Keep the private per-launch request path and other model servers' ports.
    substituteInPlace app/whisper.js \
      --replace-fail 'return platform === "darwin" || arch === "arm64"' \
        'return platform !== "win32" || arch === "arm64"' \
      --replace-fail 'const port = await freePort();' \
        'const port = this instanceof WhisperServer ? 8178 : await freePort();' \
      --replace-fail 'ggml-base-q5_1.bin' 'ggml-base.bin'
  '';

  nativeBuildInputs = [
    copyDesktopItems
    makeWrapper
  ];

  desktopItems = [
    (makeDesktopItem {
      name = "opensky";
      desktopName = manifest.productName;
      comment = manifest.description;
      exec = "opensky %U";
      icon = "opensky";
      startupWMClass = "Opensky";
      categories = [ "Utility" ];
    })
  ];

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/lib/opensky"
    cp -r app assets bin node_modules package.json LICENSE "$out/lib/opensky/"
    install -Dm644 assets/icon.png "$out/share/icons/hicolor/1024x1024/apps/opensky.png"

    # Keep only the shader cache location in the child environment. Also stop
    # Whisper if Electron crashes before its normal cleanup runs.
    voice="$out/lib/opensky/whisper"
    mkdir -p "$voice"
    ln -s ${opensky-whisper-base} "$voice/ggml-base.bin"
    cp ${whisper-cpp-vulkan.src}/LICENSE "$voice/LICENSE"
    makeWrapper ${lib.getExe' coreutils "env"} "$voice/whisper-server" \
      --add-flag -i \
      --add-flags 'XDG_CACHE_HOME="''${XDG_CACHE_HOME:-$HOME/.cache}"' \
      --add-flags '${lib.getExe' util-linux "setpriv"} --pdeathsig TERM' \
      --add-flags '${lib.getExe' whisper-cpp-vulkan "whisper-server"} --language auto --public /dev/null'

    # Opensky positions its overlay through XWayland on Hyprland.
    # Electron otherwise selects basic_text on Hyprland, which Opensky rejects.
    makeWrapper ${lib.getExe electron_45} "$out/bin/opensky" \
      --set OPENSKY_WHISPER_DIR "$voice" \
      --add-flags "$out/lib/opensky --ozone-platform=x11 --class=Opensky" \
      --add-flag "--password-store=gnome-libsecret" \
      --prefix PATH : ${desktopTools}
    makeWrapper ${lib.getExe nodejs} "$out/bin/opensky-cli" \
      --add-flags "$out/lib/opensky/bin/opensky-cli.js" \
      --prefix PATH : ${desktopTools}:${lib.makeBinPath [ ffmpeg ]}
    runHook postInstall
  '';

  meta = {
    inherit (manifest) description;
    homepage = "https://github.com/dtvillafana/opensky";
    license = lib.licenses.mit;
    mainProgram = "opensky";
    platforms = [ "x86_64-linux" ];
  };
}
