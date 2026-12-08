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
      localCredentialStore =
        suffix:
        lib.mkDefault "store --file=${lib.escapeShellArg "${config.home.homeDirectory}/.git-credentials-${suffix}"}";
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
          credential."https://github.com".helper = localCredentialStore "github";
          credential."https://gitlab.com".helper = localCredentialStore "gitlab";
          credential."https://codeberg.org".helper = localCredentialStore "codeberg";
          credential."https://git.dvilla.me".helper = localCredentialStore "dvilla";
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
