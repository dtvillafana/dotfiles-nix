{
  lib,
  stdenvNoCC,
  dpkg,
  vendor-packages,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "rapid7-insight-agent";
  version = "4.0.13.32";
  src = "${vendor-packages}/rapid7-insight-agent/rapid7-insight-agent_${finalAttrs.version}-1_amd64.deb";
  nativeBuildInputs = [ dpkg ];

  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    cp -r opt/rapid7/ir_agent/components "$out/components"
    runHook postInstall
  '';

  # The agent also installs its own binaries at runtime. Use nix-ld for both.
  dontFixup = true;

  meta = {
    description = "Rapid7 Insight Agent";
    homepage = "https://docs.rapid7.com/insight-agent/";
    license = lib.licenses.unfree;
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
