{ self, inputs, ... }:
let
  mkCapcuDell =
    secretsEnabled:
    inputs.nixpkgs.lib.nixosSystem {
      modules = [
        inputs.determinate.nixosModules.default
        self.nixosModules.hermesCapcuDell
        inputs.home-manager.nixosModules.home-manager
        inputs.sops-nix.nixosModules.sops
        self.nixosModules.baseSystem
        self.nixosModules.nixPolicy
        self.nixosModules.systemSecrets
        self.nixosModules.headscale
        self.nixosModules.desktopServices
        self.nixosModules.office
        self.nixosModules.packageUsage
        self.nixosModules.capcuDellConfig
        self.nixosModules.capcuDellDesktop
        self.nixosModules.capcuDellHardware
        self.nixosModules.capcuHome
        self.nixosModules.capcuEndpointAgents
        self.nixosModules.hermesM365Email
        self.nixosModules.localModelsBlackwell
        { home-manager.users.capcu.imports = [ self.homeModules.opencomputeruse-remmina ]; }
      ];
      specialArgs = {
        inherit secretsEnabled;
        inherit (inputs)
          home-manager
          nixvim
          llm-agents
          ;
        nodename = "capcuDell";
        system = "x86_64-linux";
      };
    };
in
{
  flake.nixosConfigurations = {
    capcuDell = mkCapcuDell true;
    capcuDellBootstrap = mkCapcuDell false;
  };
}
