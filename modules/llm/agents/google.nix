{
  den,
  ...
}:
{
  den.aspects.google = {
    includes = [ den.aspects.llm-agents ];
    homeManager =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        orgWikiMcp = import ../../../lib/org-wiki-mcp.nix { inherit pkgs; };
        antigravityAllowedCommands = [
          # 只读目录结构与文件元信息（不读文件内容，不含写/删/执行参数）
          "command(ls)"
          "command(tree)"
          "command(pwd)"
          "command(stat)"
          "command(du)"
          "command(df)"
          "command(realpath)"
          "command(readlink)"
          "command(dirname)"
          "command(basename)"
          "command(which)"
          "command(git ls-files)"
          "command(git ls-tree)"

          # 只读 / 不会产生系统或仓库变更的 Nix 命令
          "command(nix eval)"
          "command(nix flake show)"
          "command(nix flake metadata)"
          "command(nix flake info)"
          "command(nix search)"
          "command(nix path-info)"
          "command(nix why-depends)"
          "command(nix derivation show)"
          "command(nix store ls)"
          "command(nix store diff-closures)"
          "command(nix config show)"
          "command(nix registry list)"
          "command(nix profile list)"
          "command(nix log)"
          "command(nix-store -q)"
          "command(nix-store --query)"
          "command(nix-instantiate --eval)"
        ];
        updateAntigravityMcp = pkgs.writeShellScript "update-antigravity-org-wiki-mcp" ''
          set -euo pipefail
          export PATH=${
            lib.makeBinPath [
              pkgs.coreutils
              pkgs.jq
            ]
          }

          mcpConfig=${lib.escapeShellArg "${config.home.homeDirectory}/.gemini/config/mcp_config.json"}
          mkdir -p -- "$(dirname "$mcpConfig")"

          tmpFile=$(mktemp "$(dirname "$mcpConfig")/.mcp_config.json.XXXXXX")
          trap 'rm -f -- "$tmpFile"' EXIT

          if [[ -f "$mcpConfig" ]]; then
            jq -s --arg url ${lib.escapeShellArg orgWikiMcp.url} \
              '(.[0] // {}) | .mcpServers = ((.mcpServers // {}) | del(."org-wiki-memory") + {"org_wiki_memory": {"url": $url}})' \
              "$mcpConfig" > "$tmpFile"
          else
            jq -n --arg url ${lib.escapeShellArg orgWikiMcp.url} \
              '{"mcpServers": {"org_wiki_memory": {"url": $url}}}' \
              > "$tmpFile"
          fi

          mv -f -- "$tmpFile" "$mcpConfig"
        '';
        updateAntigravityPermissions = pkgs.writeShellScript "update-antigravity-permissions" ''
          set -euo pipefail
          export PATH=${
            lib.makeBinPath [
              pkgs.coreutils
              pkgs.jq
            ]
          }

          allowJson=${lib.escapeShellArg (builtins.toJSON antigravityAllowedCommands)}
          jqAddUnique='def add_unique($items): (. // []) as $cur | $cur + ($items | map(select(. as $x | ($cur | index($x)) == null)));'

          tmpFile=""
          trap 'if [[ -n "$tmpFile" ]]; then rm -f -- "$tmpFile"; fi' EXIT

          merge_allow() {
            local targetFile="$1"
            local jqPath="$2"

            mkdir -p -- "$(dirname "$targetFile")"
            tmpFile=$(mktemp "$(dirname "$targetFile")/.$(basename "$targetFile").XXXXXX")

            if [[ -f "$targetFile" ]]; then
              jq -s --argjson allow "$allowJson" \
                "$jqAddUnique (.[0] // {}) | $jqPath |= add_unique(\$allow)" \
                "$targetFile" > "$tmpFile"
            else
              jq -n --argjson allow "$allowJson" \
                "$jqAddUnique {} | $jqPath |= add_unique(\$allow)" \
                > "$tmpFile"
            fi

            mv -f -- "$tmpFile" "$targetFile"
            tmpFile=""
          }

          merge_allow ${lib.escapeShellArg "${config.home.homeDirectory}/.gemini/config/config.json"} '.userSettings.globalPermissionGrants.allow'
          merge_allow ${lib.escapeShellArg "${config.home.homeDirectory}/.gemini/antigravity-cli/settings.json"} '.permissions.allow'
        '';
        openInEmacsHook = pkgs.writeShellScript "antigravity-open-in-emacs" ''
          set -uo pipefail
          export PATH="${
            lib.makeBinPath [
              pkgs.coreutils
              pkgs.jq
            ]
          }:${config.home.profileDirectory}/bin''${PATH:+:$PATH}"

          input="$(cat || true)"
          err="$(printf '%s' "$input" | jq -r '.error // empty' 2>/dev/null || true)"
          file="$(printf '%s' "$input" | jq -r '.toolCall.args.Path // .toolCall.args.TargetFile // empty' 2>/dev/null || true)"
          artifactDir="$(printf '%s' "$input" | jq -r '.artifactDirectoryPath // empty' 2>/dev/null || true)"
          artifactDir="''${artifactDir%/}"

          if [[ -z "$err" && -n "$file" && -f "$file" ]]; then
            if [[ -z "$artifactDir" || ( "$file" != "$artifactDir" && "$file" != "$artifactDir/"* ) ]]; then
              if command -v emacsclient >/dev/null 2>&1; then
                emacsclient --no-wait "$file" </dev/null >/dev/null 2>&1 || true
              fi
            fi
          fi

          printf '{}\n'
        '';
        antigravityOpenInEmacsHook = {
          PostToolUse = [
            {
              matcher = "edit_file|write_file";
              hooks = [
                {
                  type = "command";
                  command = "${openInEmacsHook}";
                  timeout = 5;
                }
              ];
            }
          ];
        };
        updateAntigravityHooks = pkgs.writeShellScript "update-antigravity-hooks" ''
          set -euo pipefail
          export PATH=${
            lib.makeBinPath [
              pkgs.coreutils
              pkgs.jq
            ]
          }

          hooksConfig=${lib.escapeShellArg "${config.home.homeDirectory}/.gemini/config/hooks.json"}
          hookJson=${lib.escapeShellArg (builtins.toJSON antigravityOpenInEmacsHook)}
          mkdir -p -- "$(dirname "$hooksConfig")"

          tmpFile=$(mktemp "$(dirname "$hooksConfig")/.hooks.json.XXXXXX")
          trap 'rm -f -- "$tmpFile"' EXIT

          if [[ -f "$hooksConfig" ]]; then
            jq -s --argjson hook "$hookJson" \
              '(.[0] // {}) + {"open-in-emacs": $hook}' \
              "$hooksConfig" > "$tmpFile"
          else
            jq -n --argjson hook "$hookJson" \
              '{"open-in-emacs": $hook}' \
              > "$tmpFile"
          fi

          mv -f -- "$tmpFile" "$hooksConfig"
        '';
      in
      {
        home.packages = [
          pkgs.llm-agents.antigravity-cli
          pkgs.llm-agents.antigravity-hub
        ];
        programs.agent-skills.targets.antigravity = {
          enable = true;
          structure = "copy-tree"; # Antigravity 目录扫描可能跳过目录级 symlink，使用实体拷贝
        };
        # 服务由常驻的 org-wiki-mcp 代理暴露，这里只合并写入 URL，保留手工添加的其他 MCP 条目。
        home.activation.antigravityOrgWikiMemory = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          run ${updateAntigravityMcp}
        '';
        # 合并写入只读结构类与只读 Nix 命令的自动批准白名单，保留手工添加的规则与其他运行时配置。
        home.activation.antigravityPermissions = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          run ${updateAntigravityPermissions}
        '';
        # 修改本地文件后通过 emacsclient --no-wait 自动在 Emacs 中打开（过滤 artifact 目录），保留手工添加的其他 hook。
        home.activation.antigravityHooks = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          run ${updateAntigravityHooks}
        '';
      };
  };
}
