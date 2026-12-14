{
  description = "NixOS configurations for David";
  outputs =
    { self }:
    let
      pins = import ./.tack { };
      inputs = builtins.removeAttrs pins [ "_patched" ] // {
        inherit self;
      };
    in
    inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        inputs.treefmt-nix.flakeModule
        inputs.home-manager.flakeModules.home-manager
        (inputs.import-tree ./modules)
      ];

      perSystem =
        {
          lib,
          pkgs,
          system,
          ...
        }:
        {
          _module.args.pkgs = inputs.nixpkgs.legacyPackages.${system};

          packages = {
            inherit (inputs.tack.packages.${system}) tack;
          }
          // lib.optionalAttrs (system == "x86_64-linux") {
            excise = pkgs.callPackage ./packages/excise.nix {
              source = pins._meta.excise-deb;
            };
            mcp-for-blender = pkgs.callPackage ./packages/mcp-for-blender.nix {
              inherit (inputs) mcp-for-blender-src;
            };
            scriberr = pkgs.callPackage ./packages/scriberr.nix {
              source = pins._meta.scriberr-archive;
            };
            sheepit-client = pkgs.callPackage ./packages/sheepit-client.nix {
              source = pins._meta.sheepit-client-jar;
            };
          };

          treefmt = {
            projectRootFile = "flake.nix";
            programs.nixfmt.enable = true;
          };
        };
    };
}
