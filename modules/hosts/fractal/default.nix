{ self, inputs, ... }:
let
  mkFractal =
    secretsEnabled:
    inputs.nixpkgs.lib.nixosSystem {
      modules = [
        inputs.determinate.nixosModules.default
        inputs.home-manager.nixosModules.home-manager
        inputs.sops-nix.nixosModules.sops
        self.nixosModules.baseSystem
        self.nixosModules.nixPolicy
        self.nixosModules.systemSecrets
        self.nixosModules.desktopServices
        self.nixosModules.fractalConfig
        self.nixosModules.fractalHardware
        self.nixosModules.virHome
      ];
      specialArgs = {
        inherit secretsEnabled;
        inherit (inputs) llm-agents nixvim;
        nodename = "fractal";
        system = "x86_64-linux";
      };
    };
in
{
  flake.nixosConfigurations = {
    fractal = mkFractal true;
    fractalBootstrap = mkFractal false;
  };
}
