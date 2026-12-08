{ lib, pkgs }:
let
  helper = pkgs.writeShellScript "git-credential-store" ''
    file=$1
    operation=$2

    case "$operation" in
      store|erase)
        # A rejected write (for example to a SOPS-managed file) needn't
        # interrupt Git's use of the credential. Keep other errors visible.
        if diagnostic=$(LC_ALL=C ${lib.getExe pkgs.git} credential-store --file="$file" "$operation" 2>&1); then
          exit 0
        else
          status=$?
        fi
        permission_error='^fatal: unable to get credential storage lock in [0-9]+ ms: Permission denied$'
        if [[ $diagnostic =~ $permission_error ]]; then
          exit 0
        fi
        printf '%s\n' "$diagnostic" >&2
        exit "$status"
        ;;
      *)
        exec ${lib.getExe pkgs.git} credential-store --file="$file" "$operation"
        ;;
    esac
  '';
in
file: "${helper} ${lib.escapeShellArg file}"
