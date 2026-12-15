{
  config,
  pkgs,
  pkgsUnstable,
  lib,
  ...
}:
let
  unstablePkgs = with pkgsUnstable; [
    goose-cli
  ];

  ranger1 = import ../../../lib/ranger-1.nix { inherit config lib; };

  ranger1ModelComments = lib.concatMapStringsSep "\n" (
    model:
    let
      efforts = lib.concatStringsSep "/" model.supportedReasoningEfforts;
      modality = if model.vision then "vision" else "text-only";
    in
    "#   - ${model.id} (${toString model.contextLength} ctx, default: ${model.defaultReasoningEffort}, efforts: ${efforts}, ${modality})"
  ) ranger1.models;
in
{
  # ---------------------------------------------------------------------------
  # Goose Configuration
  # ---------------------------------------------------------------------------
  home = {
    file = {
      # Seeded defaults: populated on new machines, but local edits in
      # ~/.config/goose/config.yaml survive rebuilds.
      "goose-settings-defaults" = {
        target = "${config.home.homeDirectory}/.config/goose/config.defaults.yaml";
        executable = false;
        text = ''
          # Permission mode (override locally to "auto" or "approve" as needed)
          GOOSE_MODE: smart_approve

          # CLI presentation & feedback
          GOOSE_CLI_THEME: dark
          GOOSE_CLI_LIGHT_THEME: GitHub
          GOOSE_CLI_DARK_THEME: zenburn
          GOOSE_CLI_SHOW_THINKING: true
          GOOSE_CLI_BELL: true
          GOOSE_CLI_MIN_PRIORITY: 0.0
          RANDOM_THINKING_MESSAGES: false

          # Turn budgets & compaction trigger
          GOOSE_MAX_TURNS: 100
          GOOSE_SUBAGENT_MAX_TURNS: 50
          GOOSE_AUTO_COMPACT_THRESHOLD: 0.8

          # Optional extension toggles (enable locally or on demand via Extension Manager)
          extensions:
            chatrecall:
              enabled: false
            summarize:
              enabled: false
            code_execution:
              enabled: false
            devenv:
              enabled: false
            github:
              enabled: false
            terraform:
              enabled: false
            opentofu:
              enabled: false
            nixos:
              enabled: false
        '';
      };

      # Enforced template: always takes precedence over ~/.config/goose/config.yaml
      # on activation so core provider, security, and Nix-managed paths travel
      # identically across every machine.
      "goose-settings-template" = {
        target = "${config.home.homeDirectory}/.config/goose/config.tmpl.yaml";
        executable = false;
        text = ''
          # Provider & Model (LiteLLM on ranger-1; discovered dynamically via model/info)
          # Goose omits reasoning_effort so LiteLLM applies each model's server-side default:
          ${ranger1ModelComments}
          active_provider: litellm
          providers:
            litellm:
              enabled: true
              model: ${ranger1.defaultModel}
              configured: true
          # Do not include /v1 — Goose appends model/info and LITELLM_BASE_PATH (default: v1/chat/completions)
          LITELLM_HOST: ${ranger1.litellmHost}
          LITELLM_TIMEOUT: 600
          LITELLM_SUPPORTS_STREAMING: true

          # Context window & compaction ceiling (matches default model context;
          # lower to 200000 / 160000 for 200K models or 131072 / 110000 for 128K models)
          GOOSE_CONTEXT_LIMIT: ${toString ranger1.defaultContextLength}
          GOOSE_AUTO_COMPACT_TOKEN_LIMIT: 225000

          # Secrets, Security & Privacy
          # Keyring disabled so Goose consistently reads LITELLM_API_KEY from ~/.config/goose/secrets.yaml
          # across CLI, Zed ACP, T3 Code, and headless sessions.
          GOOSE_DISABLE_KEYRING: true
          GOOSE_TELEMETRY_ENABLED: false
          SECURITY_PROMPT_ENABLED: true

          # Hierarchical project instruction files
          CONTEXT_FILE_NAMES:
            - .goosehints
            - AGENTS.md
            - CLAUDE.md

          extensions:
            developer:
              enabled: true
              type: platform
              name: developer
              description: Write and edit files, and execute shell commands
              display_name: Developer
              bundled: true
              available_tools: []
            analyze:
              enabled: true
              type: platform
              name: analyze
              description: 'Analyze code structure with tree-sitter: directory overviews, file details, symbol call graphs'
              display_name: Analyze
              bundled: true
              available_tools: []
            summon:
              enabled: true
              type: platform
              name: summon
              description: Load knowledge and delegate tasks to subagents
              display_name: Summon
              bundled: true
              available_tools: []
            skills:
              enabled: true
              type: platform
              name: skills
              description: Discover and provide skill instructions from filesystem and builtins
              display_name: Skills
              bundled: true
              available_tools: []
            todo:
              enabled: true
              type: platform
              name: todo
              description: Enable a todo list for goose so it can keep track of what it is doing
              display_name: Todo
              bundled: true
              available_tools: []
            tom:
              enabled: true
              type: platform
              name: tom
              description: Inject custom context into every turn via GOOSE_MOIM_MESSAGE_TEXT and GOOSE_MOIM_MESSAGE_FILE environment variables
              display_name: Top Of Mind
              bundled: true
              available_tools: []
            extensionmanager:
              enabled: true
              type: platform
              name: Extension Manager
              description: Enable extension management tools for discovering, enabling, and disabling extensions
              display_name: Extension Manager
              bundled: true
              available_tools: []
            scheduler:
              enabled: true
              type: platform
              name: scheduler
              description: Create and manage scheduled recipe execution
              display_name: Scheduler
              bundled: true
              available_tools: []
            apps:
              enabled: true
              type: platform
              name: apps
              description: Create and manage custom Goose apps through chat. Apps are HTML/CSS/JavaScript and run in sandboxed windows.
              display_name: Apps
              bundled: true
              available_tools: []
            chatrecall:
              type: platform
              name: chatrecall
              description: Search past conversations and load session summaries for contextual memory
              display_name: Chat Recall
              bundled: true
              available_tools: []
            summarize:
              type: platform
              name: summarize
              description: Load files/directories and get an LLM summary in a single call
              display_name: Summarize
              bundled: true
              available_tools: []
            code_execution:
              type: platform
              name: code_execution
              description: Goose will make extension calls through code execution, saving tokens
              display_name: Code Mode
              bundled: true
              available_tools: []
            devenv:
              type: stdio
              name: devenv
              description: Devenv MCP server for Nix developer environments
              cmd: ${pkgsUnstable.devenv}/bin/devenv
              args:
                - mcp
              envs: {}
              env_keys: []
              timeout: 300
              bundled: false
              available_tools: []
            github:
              type: stdio
              name: github
              description: GitHub MCP server for repositories, issues, and pull requests
              cmd: ${config.home.homeDirectory}/.local/bin/github-mcp-server-start
              args: []
              envs: {}
              env_keys: []
              timeout: 300
              bundled: false
              available_tools: []
            terraform:
              type: stdio
              name: terraform
              description: Terraform Registry MCP server
              cmd: ${config.home.homeDirectory}/.local/bin/terraform-mcp-server-start
              args: []
              envs: {}
              env_keys: []
              timeout: 300
              bundled: false
              available_tools: []
            opentofu:
              type: stdio
              name: opentofu
              description: OpenTofu Registry MCP server
              cmd: ${config.home.homeDirectory}/.local/bin/opentofu-mcp-server-start
              args: []
              envs: {}
              env_keys: []
              timeout: 300
              bundled: false
              available_tools: []
            nixos:
              type: stdio
              name: nixos
              description: NixOS packages, options, and Home Manager MCP server
              cmd: ${config.home.homeDirectory}/.local/bin/mcp-nixos-start
              args: []
              envs: {}
              env_keys: []
              timeout: 300
              bundled: false
              available_tools: []
        '';
      };
    };

    # ---------------------------------------------------------------------------
    # Activation script:
    #   1. Three-way YAML merge: defaults * local * enforced (pruning legacy xAI keys)
    #   2. Sync LITELLM_API_KEY from OpNix into ~/.config/goose/secrets.yaml (0600)
    # ---------------------------------------------------------------------------
    activation.mergeGooseSettings =
      lib.hm.dag.entryAfter
        [
          "writeBoundary"
          "retrieveOpnixSecrets"
        ]
        ''
          merge_goose_config() {
            local target="$1"
            local defaults="$2"
            local enforced="$3"
            local dir
            dir="$(dirname "$target")"

            mkdir -p "$dir"

            local tmp_target tmp_cleaned
            tmp_target="$(mktemp "$dir/.config.yaml.XXXXXX")"
            tmp_cleaned="$(mktemp "$dir/.config.cleaned.XXXXXX")"
            chmod 600 "$tmp_target" "$tmp_cleaned"

            if [ -f "$target" ] && [ -s "$target" ] && ${pkgs.yq-go}/bin/yq eval -e 'type == "!!map"' "$target" >/dev/null 2>&1; then
              # Remove legacy flat provider keys, deprecated xAI settings, and stale litellm block before merging
              ${pkgs.yq-go}/bin/yq eval 'del(.XAI_HOST, .GOOSE_PROVIDER, .GOOSE_MODEL, .xai_configured, .providers.xai, .providers.litellm)' "$target" > "$tmp_cleaned"
              ${pkgs.yq-go}/bin/yq eval-all '. as $item ireduce ({}; . * $item)' "$defaults" "$tmp_cleaned" "$enforced" > "$tmp_target"
            else
              ${pkgs.yq-go}/bin/yq eval-all '. as $item ireduce ({}; . * $item)' "$defaults" "$enforced" > "$tmp_target"
            fi

            rm -f "$tmp_cleaned"
            chmod 600 "$tmp_target"
            mv --force "$tmp_target" "$target"
          }

          sync_goose_secrets() {
            local key_file=${lib.escapeShellArg ranger1.litellmMasterKeyPath}
            local secrets_file="$HOME/.config/goose/secrets.yaml"
            local dir
            dir="$(dirname "$secrets_file")"

            if [ ! -s "$key_file" ]; then
              echo "WARNING: LiteLLM master key not found at $key_file; skipping $secrets_file sync" >&2
              return 0
            fi

            mkdir -p "$dir"

            local tmp_secrets api_key
            tmp_secrets="$(mktemp "$dir/.secrets.yaml.XXXXXX")"
            chmod 600 "$tmp_secrets"

            api_key="$(tr -d '\r\n' < "$key_file")"

            if [ -f "$secrets_file" ] && [ -s "$secrets_file" ] && ${pkgs.yq-go}/bin/yq eval -e 'type == "!!map"' "$secrets_file" >/dev/null 2>&1; then
              LITELLM_API_KEY="$api_key" ${pkgs.yq-go}/bin/yq eval '.LITELLM_API_KEY = strenv(LITELLM_API_KEY) | del(.XAI_API_KEY)' "$secrets_file" > "$tmp_secrets"
            else
              LITELLM_API_KEY="$api_key" ${pkgs.yq-go}/bin/yq eval --null-input '.LITELLM_API_KEY = strenv(LITELLM_API_KEY)' > "$tmp_secrets"
            fi

            chmod 600 "$tmp_secrets"
            mv --force "$tmp_secrets" "$secrets_file"
          }

          merge_goose_config \
            "$HOME/.config/goose/config.yaml" \
            "$HOME/.config/goose/config.defaults.yaml" \
            "$HOME/.config/goose/config.tmpl.yaml"

          sync_goose_secrets
        '';

    packages =
      unstablePkgs
      ++ (with pkgs; [
        jq
        yq-go
        github-mcp-server
      ]);
  };
}
