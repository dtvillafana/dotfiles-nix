{ self, ... }:
{
  flake.homeModules.zsh =
    {
      config,
      lib,
      nixvim,
      system,
      osConfig,
      pkgs,
      secretsEnabled ? true,
      ...
    }:
    let
      dotfiles = "${config.home.homeDirectory}/git-repos/dotfiles-nix";
      flakeTarget = "path:${dotfiles}#${osConfig.networking.hostName}";
      tack = self.packages.${system}.tack;
      refresh = lib.getExe (
        pkgs.writeShellApplication {
          name = "refresh-nixos";
          text = ''
            cd "${dotfiles}"
            ${lib.getExe tack} update "$@"

            rebuild() {
              nixos-rebuild switch --flake "${flakeTarget}" --refresh --sudo
            }

            started=$EPOCHSECONDS
            rebuild || {
              failure=$?
              module=modules/hm-features/agent-deck.nix
              before=$(<"$module")
              determinate-nixd fix hashes --since "$started" --auto-apply "$module" || exit "$failure"
              [[ $(<"$module") != "$before" ]] || exit "$failure"
              echo "Updated Agent Deck's vendorHash. Retrying the rebuild once." >&2
              rebuild
            }
          '';
        }
      );
      cleanup = "sudo nix-collect-garbage -d && sudo nix store optimise";
      sopsSshKey = "${config.home.homeDirectory}/.ssh/id_ed25519";
    in
    {
      home.packages = [ tack ];

      programs = {
        direnv = {
          enable = true;
          enableZshIntegration = true;
          nix-direnv.enable = true;
        };

        nix-index = {
          enable = true;
          enableZshIntegration = true;
        };

        zsh = {
          enable = true;
          plugins = [
            {
              name = "powerlevel10k";
              src = pkgs.zsh-powerlevel10k;
              file = "share/zsh-powerlevel10k/powerlevel10k.zsh-theme";
            }
          ];
          syntaxHighlighting.enable = true;
          enableCompletion = true;
          autocd = false;
          autosuggestion.enable = true;
          sessionVariables = {
            EDITOR = lib.getExe pkgs.neovim;
          }
          // lib.optionalAttrs secretsEnabled {
            SOPS_AGE_SSH_PRIVATE_KEY_FILE = sopsSshKey;
            SOPS_AGE_KEY_CMD = "${lib.getExe pkgs.ssh-to-age} -private-key -i ${sopsSshKey}";
          };
          oh-my-zsh = {
            enable = true;
            plugins = [
              "git"
              "direnv"
            ];
          };
          shellAliases = {
            nv = lib.getExe nixvim.packages.${system}.default;
            nvd = "nix run $HOME/git-repos/nixvim";
            q = "exit";
            lg = "lazygit";
            nr = ''nixos-rebuild switch --flake "${flakeTarget}" --sudo --no-reexec --no-update-lock-file --no-write-lock-file'';
            nrb = ''nixos-rebuild boot --flake "${flakeTarget}" --sudo --no-reexec --no-update-lock-file --no-write-lock-file'';
            nrf = refresh;
            nrc = "${refresh} nixvim nix-index-database agent-deck-src llm-agents && ${cleanup}";
            nrfc = "${refresh} && ${cleanup}";
            sync-repos = "sync-repos";
          };
          initContent = ''
            # Enable Powerlevel10k instant prompt
            if [[ -r "''${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-''${(%):-%n}.zsh" ]]; then
              source "''${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-''${(%):-%n}.zsh"
            fi

            # To customize prompt, run `p10k configure` or edit ~/.p10k.zsh
            [[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh
          '';
        };
      };
    };
}
