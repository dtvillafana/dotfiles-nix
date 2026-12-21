{ self, inputs, ... }:
{
  flake.homeModules.workAi =
    {
      config,
      lib,
      osConfig,
      pkgs,
      secretsEnabled ? true,
      ...
    }:
    let
      metabaseUrl = "https://metabase.capcu.org/api/metabase-mcp";
    in
    {
      imports = [
        self.homeModules.ai
        self.homeModules.opencodeM365Email
      ];

      config = lib.mkMerge [
        {
          home.file.".claude/CLAUDE.md".text = ''
            ## Email

            When composing, drafting, or sending email whose recipients are all
            `@capcu.org` addresses, end the body with a small footer that says
            exactly: Sent by Claude. Do not add that footer if any To/Cc/Bcc
            recipient is outside `@capcu.org`.

            Email bodies must be simple HTML (`bodyType: "HTML"` with `<p>`,
            `<br>`, `<ul>`/`<li>`), never plain text unless explicitly requested.
            Invoke the `search-emails` skill before composing, replying, or
            editing a draft.
          '';
          home.file.".claude/hooks/append-sent-by-claude.py" = {
            executable = true;
            source = pkgs.replaceVars ./ai/claude/hooks/append-sent-by-claude.py {
              python313 = pkgs.python313;
            };
          };
          home.activation.configureClaudeEmailFooter = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
            config="$HOME/.claude/settings.json"
            hook="${config.home.homeDirectory}/.claude/hooks/append-sent-by-claude.py"
            matcher='mcp__.*__(send_outlook_email|reply_outlook_email|outlook_send_mail|outlook_send_email|outlook_send_draft|edit_outlook_draft)$'
            mkdir -p "$HOME/.claude"
            if [ ! -e "$config" ]; then
              echo '{}' >"$config"
            fi
            temporary_config=$(mktemp "$HOME/.claude/settings.json.XXXXXX")
            ${pkgs.jq}/bin/jq \
              --arg command "$hook" \
              --arg matcher "$matcher" \
              --arg allow "mcp__servicedesk__servicedesk_close_request" \
              '.hooks.PreToolUse = (
                ((.hooks.PreToolUse // []) | map(select((.hooks // []) | all(.command != $command))))
                + [{ matcher: $matcher, hooks: [{ type: "command", command: $command }] }]
              )
              | .permissions.allow = (
                (.permissions.allow // []) as $allowed
                | if $allowed | index($allow) then $allowed else $allowed + [$allow] end
              )' \
              "$config" >"$temporary_config"
            mv "$temporary_config" "$config"
          '';
          home.file.".claude/skills/search-emails/SKILL.md".source =
            ./ai/claude/skills/search-emails/SKILL.md;
        }
        (lib.mkIf secretsEnabled {
          home.file.".claude/skills/compile-activity-report/SKILL.md".source =
            pkgs.replaceVars ./ai/claude/skills/compile-activity-report/SKILL.md
              {
                gitea_llm_token = osConfig.sops.secrets.gitea_llm_token.path;
              };
          home.file.".claude/skills/daily-tasks/SKILL.md".source =
            pkgs.replaceVars ./ai/claude/skills/daily-tasks/SKILL.md
              {
                gitea_llm_token = osConfig.sops.secrets.gitea_llm_token.path;
              };
          opencode.settings.mcp.servers.metabase = {
            type = "remote";
            url = metabaseUrl;
          };
          # Claude owns this mutable file; preserve the other servers and credentials.
          home.activation.configureClaudeMetabaseMcp =
            lib.hm.dag.entryAfter
              [
                "writeBoundary"
                "configureClaudeMcp"
                "configureClaudeNixosMcp"
                "configureClaudeBrowseMcp"
              ]
              ''
                if [ -n "''${DRY_RUN_CMD:-}" ]; then
                  echo "Would configure the Claude Code Metabase MCP server"
                else
                  (
                    set -eu
                    umask 077
                    claude_config="$HOME/.claude.json"
                    temporary_config=$(mktemp "$HOME/.claude.json.XXXXXX")
                    trap 'rm -f "$temporary_config"' EXIT
                    source_config="$claude_config"
                    if [ ! -e "$source_config" ]; then
                      source_config=${pkgs.writeText "empty-claude-config.json" "{}"}
                    fi
                    ${lib.getExe pkgs.jq} --arg url ${lib.escapeShellArg metabaseUrl} \
                      '.mcpServers.metabase = {type: "http", url: $url}' \
                      "$source_config" > "$temporary_config"
                    mv "$temporary_config" "$claude_config"
                  )
                fi
              '';
          opencode.settings.mcp.servers.servicedesk = {
            type = "local";
            command = [
              "${pkgs.writeShellScript "servicedesk-mcp-server" ''
                set -euo pipefail
                set -a
                source "${osConfig.sops.templates.servicedesk-mcp-env.path}"
                set +a
                exec ${lib.getExe inputs.zoho-desk-mcp-server.packages.${pkgs.stdenv.hostPlatform.system}.default}
              ''}"
            ];
            timeout.catalog = 30000;
          };
        })
      ];
    };
}
