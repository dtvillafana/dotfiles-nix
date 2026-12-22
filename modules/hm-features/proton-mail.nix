{ inputs, self, ... }:
{
  perSystem =
    { pkgs, system, ... }:
    {
      packages = pkgs.lib.optionalAttrs (system == "x86_64-linux") {
        protonmail-bridge-mcp = pkgs.callPackage ../../packages/protonmail-bridge-mcp { };
        protonmail-bridge-seeded = pkgs.protonmail-bridge.overrideAttrs {
          version = "3.27.3+git";
          vendorHash = "sha256-mfDtRWyT5MAK7Z56RuA8BOyTdPv7h8ovkuATrtIl/Gs=";
          src = {
            outPath = inputs.proton-bridge-src;
            inherit (inputs._meta.proton-bridge-src) rev;
          };
        };
      };
    };

  flake.nixosModules.protonMailSharedSeed =
    {
      lib,
      secretsEnabled ? true,
      ...
    }:
    lib.mkIf secretsEnabled {
      sops.secrets.proton-bridge-seed = {
        sopsFile = ../../secrets/proton-bridge-seed.json;
        format = "json";
        key = "";
        owner = "vir";
        mode = "0400";
      };
    };

  flake.homeModules.protonMail =
    {
      lib,
      osConfig ? { },
      pkgs,
      ...
    }:
    let
      inherit (self.packages.${pkgs.stdenv.hostPlatform.system})
        protonmail-bridge-mcp
        protonmail-bridge-seeded
        ;
      seedFile = osConfig.sops.secrets.proton-bridge-seed.path or null;
      bridge =
        if seedFile == null then
          pkgs.protonmail-bridge
        else
          pkgs.writeShellScriptBin "protonmail-bridge" ''
            export PROTON_BRIDGE_PASSWORD_SEED_FILE=${lib.escapeShellArg seedFile}
            exec ${lib.getExe protonmail-bridge-seeded} "$@"
          '';
    in
    {
      key = "dotfiles-nix-proton-mail";
      imports = [ self.homeModules.ai ];
      home.packages = [
        protonmail-bridge-mcp
        bridge
        pkgs.pass
      ];
      home.file.".config/opencode/skills/proton-mail/SKILL.md".source = ./proton-mail/SKILL.md;
      systemd.user.services.protonmail-bridge = {
        Unit = {
          Description = "Proton Mail Bridge";
          StartLimitIntervalSec = 60;
          StartLimitBurst = 4;
        };
        Service = {
          Type = "exec";
          Environment = [ "PATH=${lib.makeBinPath [ pkgs.pass ]}:/run/current-system/sw/bin" ];
          ExecStart = "${lib.getExe' bridge "protonmail-bridge"} --noninteractive";
          Restart = "on-failure";
          RestartSec = "3s";
        };
      };
      opencode.settings.mcp.servers.protonmail_bridge = {
        type = "local";
        command = [ (lib.getExe protonmail-bridge-mcp) ];
        environment = lib.optionalAttrs (seedFile != null) {
          PROTON_BRIDGE_PASSWORD_SEED_FILE = seedFile;
        };
        timeout = {
          startup = 120000;
          execution = 120000;
        };
      };
    };
}
