{
  lib,
  fetchurl,
  source,
  buildFHSEnv,
  writeShellScript,
  ...
}:
let
  client = fetchurl {
    inherit (source) url sha256;
  };
in
buildFHSEnv {
  pname = "sheepit-client";
  version = "7.26132";
  targetPkgs =
    p: with p; [
      jdk17_headless
      glibc
      zlib
      zstd
      stdenv.cc.cc.lib
      libGL
      libx11
      libxext
      libxi
      libxrender
      libxxf86vm
      libxfixes
      libxkbcommon
      libsm
      libice
      libxcb
      wayland
      systemd
      numactl
      openssl
      cacert
    ];
  runScript = writeShellScript "sheepit-client" ''
    export LD_LIBRARY_PATH=/run/opengl-driver/lib:/run/opengl-driver-32/lib:''${LD_LIBRARY_PATH:-}
    exec java -jar ${client} "$@"
  '';
  meta = {
    description = "Pinned legacy SheepIt client for Pascal GPUs and pre-AVX CPUs";
    homepage = "https://www.sheepit-renderfarm.com";
    license = lib.licenses.gpl2Only;
    platforms = [ "x86_64-linux" ];
    mainProgram = "sheepit-client";
  };
}
