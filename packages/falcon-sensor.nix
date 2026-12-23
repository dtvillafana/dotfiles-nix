{
  lib,
  stdenvNoCC,
  dpkg,
  vendor-packages,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "falcon-sensor";
  version = "8.13.0-19705";
  src = "${vendor-packages}/falcon-sensor/falcon-sensor_${finalAttrs.version}_amd64.deb";
  nativeBuildInputs = [ dpkg ];

  installPhase = ''
    runHook preInstall
    cp -r opt/CrowdStrike "$out"
    test -x "$out/falconctl"
    test -x "$out/falcond"
    runHook postInstall
  '';

  # Preserve the vendor's binaries and versioned symlinks for sensor updates.
  dontFixup = true;
  meta = {
    description = "CrowdStrike Falcon Sensor";
    license = lib.licenses.unfree;
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
