{ ... }:
{
  flake.homeModules.git =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      credentialStore = import ./_git-credential-store.nix { inherit lib pkgs; };
    in
    {
      programs.git = {
        enable = true;
        settings = {
          user = {
            name = "dtvillafana";
            email = "82293276+dtvillafana@users.noreply.github.com";
          };
          core.sshCommand = "${pkgs.openssh}/bin/ssh";
          credential."https://github.com".helper =
            credentialStore "${config.home.homeDirectory}/.git-credentials-github";
          credential."https://gitlab.com".helper =
            credentialStore "${config.home.homeDirectory}/.git-credentials-gitlab";
          credential."https://codeberg.org".helper =
            credentialStore "${config.home.homeDirectory}/.git-credentials-codeberg";
          credential."https://git.dvilla.me".helper =
            credentialStore "${config.home.homeDirectory}/.git-credentials-dvilla";
        };
        lfs.enable = true;
      };
    };

  flake.homeModules.lazygit =
    { lib, pkgs, ... }:
    {
      home.packages = [
        (pkgs.writeShellScriptBin "lazygit" ''
          # OpenCode's embedded terminal can turn Shift+P into p:
          # https://github.com/anomalyco/opencode/issues/65345
          export TCELL_KEYBOARD_PROTOCOL="''${TCELL_KEYBOARD_PROTOCOL:-legacy}"
          exec ${lib.getExe pkgs.lazygit} "$@"
        '')
      ];
    };
}
