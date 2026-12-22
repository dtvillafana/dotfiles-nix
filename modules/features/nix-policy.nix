{ ... }:
{
  flake.nixosModules.nixPolicy =
    { config, lib, ... }:
    let
      profileUsers = lib.filter (user: builtins.hasAttr user config.users.users) [
        "vir"
        "capcu"
      ];
    in
    {
      nixpkgs.config.allowUnfree = true;
      nix.settings = {
        trusted-users = [ "root" ] ++ profileUsers;
        experimental-features = [
          "nix-command"
          "flakes"
          "wasm-builtin"
          "parallel-eval"
        ];
        max-jobs = lib.mkDefault "auto";
        auto-optimise-store = true;
        http-connections = 50;
        connect-timeout = 5;
        fallback = true;
        builders-use-substitutes = true;
        extra-substituters = [ "https://cache.numtide.com" ];
        extra-trusted-public-keys = [
          "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
        ];
      };
      nix.gc = {
        automatic = true;
        dates = "weekly";
      };

      systemd.services.nix-gc.preStart = ''
        set -o pipefail
        find "''${NIX_STATE_DIR:-/nix/var/nix}/profiles" -type l -lname '*-link' -print0 |
          while IFS= read -r -d "" profile; do
            target=$(readlink -- "$profile") || continue
            if [[ $target =~ ^(.+)-[0-9]+-link$ && ''${BASH_REMATCH[1]} == "''${profile##*/}" ]]; then
              ${config.nix.package.out}/bin/nix-env --profile "$profile" --delete-generations +3
            fi
          done
      '';
    };
}
