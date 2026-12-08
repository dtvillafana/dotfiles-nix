{ lib, pkgs }:
let
  helper = pkgs.writeShellScript "git-credential-store-read-only" ''
    # SOPS owns updates to this file. Git can only look up credentials.
    if [ "$2" = get ]; then
      exec ${lib.getExe pkgs.git} credential-store --file="$1" get
    fi
  '';
in
file: "${helper} ${lib.escapeShellArg file}"
