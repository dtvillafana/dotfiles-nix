{
  lib,
  buildNpmPackage,
  copyDesktopItems,
  coreutils,
  curl,
  electron_45,
  ffmpeg,
  grim,
  jq,
  makeDesktopItem,
  makeWrapper,
  nodejs,
  opensky-src,
  opensky-whisper-base,
  util-linux,
  whisper-cpp,
  wl-clipboard,
  wlrctl,
  wtype,
  xdg-utils,
  xdotool,
}:

let
  manifest = builtins.fromJSON (builtins.readFile "${opensky-src}/package.json");
  # Linux setup probes this endpoint before offering microphone access.
  startWhisper = ''
    whisperReady() {
      ${lib.getExe curl} -qfs --noproxy '*' --max-time 0.25 http://127.0.0.1:8178/health \
        | ${lib.getExe jq} -e '.status == "ok"' >/dev/null 2>&1
    }
    if [[ -z ''${OPENSKY_WHISPER_PORT:-} && " $* " != *" --stop "* ]] && ! whisperReady; then
      # makeWrapper execs Electron, so the server dies with the app. Keep
      # provider keys out of the child and transcripts out of session logs.
      ${lib.getExe' coreutils "env"} -i ${lib.getExe' util-linux "setpriv"} --pdeathsig TERM \
        ${lib.getExe' whisper-cpp "whisper-server"} --model ${opensky-whisper-base} \
        --host 127.0.0.1 --port 8178 --language auto --public /dev/null \
        </dev/null >/dev/null 2>&1 &
      server=$!
      for attempt in {1..100}; do
        if whisperReady; then break; fi
        if ! kill -0 "$server" 2>/dev/null || (( attempt == 100 )); then
          echo "Opensky: Whisper did not start on 127.0.0.1:8178. Typing is still available." >&2
          break
        fi
        ${lib.getExe' coreutils "sleep"} 0.05
      done
    fi
  '';
  desktopTools = lib.makeBinPath [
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
  npmDepsHash = "sha256-CIA7Ydgh6j4eQt7ajGc7XTdvO1+fMRrGExtPvbpZp7o=";
  npmInstallFlags = [ "--omit=dev" ];
  npmRebuildFlags = [ "--ignore-scripts" ];
  dontNpmBuild = true;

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

    # Opensky positions its overlay through XWayland on Hyprland.
    # Electron otherwise selects basic_text on Hyprland, which Opensky rejects.
    makeWrapper ${lib.getExe electron_45} "$out/bin/opensky" \
      --run ${lib.escapeShellArg startWhisper} \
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
