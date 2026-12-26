{ self, inputs, ... }:
let
  mkRogdesktop =
    secretsEnabled:
    inputs.nixpkgs.lib.nixosSystem {
      modules = [
        inputs.determinate.nixosModules.default
        inputs.home-manager.nixosModules.home-manager
        self.nixosModules.hermesRogdesktop
        inputs.sops-nix.nixosModules.sops
        self.nixosModules.baseSystem
        self.nixosModules.nixPolicy
        self.nixosModules.systemSecrets
        self.nixosModules.headscale
        self.nixosModules.desktopServices
        self.nixosModules.office
        self.nixosModules.printing3d
        self.nixosModules.rogdesktopConfig
        self.nixosModules.rogdesktopMonitors
        self.nixosModules.rogdesktopHardware
        self.nixosModules.virHome
        self.nixosModules.agent-deck-grok-routine-vir
        self.nixosModules.protonMailSharedSeed
        self.nixosModules.blender
        self.nixosModules.capcuHome
        self.nixosModules.guestHome
        self.nixosModules.experiment
        self.nixosModules.localModelsPascal
        self.nixosModules.sheepit
        # Follow PipeWire's default input so Hex can share the mic with browsers.
        {
          home-manager.users.vir = {
            imports = inputs.nixpkgs.lib.optionals secretsEnabled [ self.homeModules.agent-deck-grok-pilot ];
            programs.hex.settings.microphone = null;
          };
        }
        {
          home-manager.users.capcu = {
            imports = [ self.homeModules.opensky ];
            # vir's Browse relay uses the upstream default port on this host.
            browse.relayPort = 19990;
          };
        }
      ];
      specialArgs = {
        inherit secretsEnabled;
        inherit (inputs)
          home-manager
          nixvim
          llm-agents
          ;
        nodename = "rogdesktop";
        system = "x86_64-linux";
      };
    };
in
{
  flake.nixosConfigurations = {
    rogdesktop = mkRogdesktop true;
    rogdesktopBootstrap = mkRogdesktop false;
  };
}
