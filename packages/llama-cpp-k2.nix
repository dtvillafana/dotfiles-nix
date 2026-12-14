{
  lib,
  llama-cpp,
  llama-cpp-k2-src,
}:
llama-cpp.overrideAttrs (old: {
  version = "0.8.0-parserfix";
  src = llama-cpp-k2-src;
  # The pinned source already initializes the backend in test-llama-archs.cpp.
  patches = builtins.filter (
    patch: !lib.hasInfix "07ccce23cf7fe3c84e13d810accff672b1d966bf" (toString patch)
  ) (old.patches or [ ]);
  # This source predates the move to ui/apps/chat in the nixpkgs package.
  npmRoot = "tools/ui";
  npmDepsHash = "sha256-XLtEZsSFdk+2SyfXzBp8HQ2e27PQPpDCn1YjePU1/9w=";
  cmakeFlags =
    builtins.filter (
      flag: !(lib.hasPrefix "-DLLAMA_BUILD_NUMBER" flag || lib.hasPrefix "-DLLAMA_BUILD_COMMIT" flag)
    ) old.cmakeFlags
    ++ [
      (lib.cmakeFeature "LLAMA_BUILD_NUMBER" "11960")
      (lib.cmakeFeature "LLAMA_BUILD_COMMIT" "8642541b2")
    ];
  preConfigure = ''
    pushd "$npmRoot"
    LLAMA_BUILD_NUMBER=11960 npm run build
    popd
  '';
})
