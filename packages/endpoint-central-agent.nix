{
  lib,
  stdenvNoCC,
  vendor-packages,
}:
stdenvNoCC.mkDerivation {
  pname = "endpoint-central-agent";
  version = "11.5.2640.25.L";
  src = "${vendor-packages}/endpoint-central-agent/UEMS_LinuxAgent_x64.bin";
  dontUnpack = true;

  # Extract the installer's embedded archive without running registration at build time.
  installPhase = ''
    runHook preInstall
    marker=$(grep -anm1 '^::tar::$' "$src" | cut -d: -f1)
    mkdir -p "$out"
    tail -n "+$((marker + 1))" "$src" | tar -xJf - -C "$out" --strip-components=2 manageengine/uems_agent
    test -x "$out/bin/dcregister"
    test -x "$out/bin/dcservice"
    runHook postInstall
  '';

  dontFixup = true;
  meta = {
    description = "ManageEngine Endpoint Central Linux Agent";
    license = lib.licenses.unfree;
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
