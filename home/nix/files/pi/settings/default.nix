{
  config,
  pkgs,
  pkgsUnstable,
  lib,
  ...
}:
let
  unstablePkgs = with pkgsUnstable; [
    pi-coding-agent
  ];

  ranger1 = import ../../../lib/ranger-1.nix { inherit config lib; };

  piSettingsDefaults = {
    defaultProvider = ranger1.providerId;
    inherit (ranger1) defaultModel defaultThinkingLevel;
    theme = "system";
    hideThinkingBlock = false;
    steeringMode = "one-at-a-time";
    followUpMode = "one-at-a-time";
    doubleEscapeAction = "tree";
    tuiMode = "fullscreen";
    quietStartup = false;
    collapseChangelog = true;
  };

  piModelThinkingLevels = lib.listToAttrs (
    map (model: {
      name = "${ranger1.providerId}/${model.id}";
      value = if model.defaultReasoningEffort == "none" then "off" else model.defaultReasoningEffort;
    }) ranger1.models
  );

  piSettingsTemplate = {
    "$schema" = "https://pi.dev/schemas/settings.schema.json";
    enableAnalytics = false;
    defaultProjectTrust = "ask";
    enableSkillCommands = true;
    modelThinkingLevels = piModelThinkingLevels;
    compaction = {
      enabled = true;
      reserveTokens = 32768;
      keepRecentTokens = 20000;
    };
    branchSummary = {
      reserveTokens = 16384;
      skipPrompt = false;
    };
    images = {
      autoResize = true;
      blockImages = false;
    };
    httpIdleTimeoutMs = 600000;
    retry = {
      enabled = true;
      maxRetries = 3;
      baseDelayMs = 2000;
      maxAgentDelayMs = 60000;
      provider = {
        timeoutMs = 600000;
        maxRetries = 0;
        maxRetryDelayMs = 60000;
      };
    };
    terminal = {
      showImages = true;
      showTerminalProgress = true;
    };
    markdown = {
      mermaid = "streaming";
    };
    notices = {
      reasoningDrops = true;
    };
  };

  piRanger1Models = map (
    model:
    {
      inherit (model) id name reasoning;
      thinkingLevelMap = ranger1.mkPiThinkingLevelMap model.supportedReasoningEfforts;
      input = [ "text" ] ++ lib.optional model.vision "image";
      cost = {
        input = 0;
        output = 0;
        cacheRead = 0;
        cacheWrite = 0;
      };
      contextWindow = model.contextLength;
      maxTokens = model.maxOutputTokens;
    }
    // lib.optionalAttrs model.vision {
      inputLimits = {
        images = {
          resize = {
            maxWidth = 1024;
            maxHeight = 1024;
          };
        };
      };
    }
  ) ranger1.models;

  piModelsTemplate = {
    "$schema" = "https://pi.dev/schemas/models.schema.json";
    providers = {
      ${ranger1.providerId} = {
        name = ranger1.providerName;
        inherit (ranger1) baseUrl;
        api = "openai-completions";
        apiKey = "!${pkgs.coreutils}/bin/cat '${ranger1.litellmMasterKeyPath}'";
        compat = {
          supportsStore = false;
          supportsDeveloperRole = false;
          supportsReasoningEffort = true;
          supportsUsageInStreaming = false;
          thinkingFormat = "openai";
        };
        models = piRanger1Models;
      };
    };
  };
in
{
  # ---------------------------------------------------------------------------
  # Pi Coding Agent Configuration
  # References:
  #   - https://docs.pi.dev/latest/configuration
  #   - https://docs.pi.dev/latest/settings
  #   - https://docs.pi.dev/latest/models-configuration
  # ---------------------------------------------------------------------------
  home = {
    file = {
      # Seeded defaults: populated on new machines, but local edits in
      # ~/.pi/agent/settings.json (e.g. via /settings, /model Ctrl+S, or
      # /thinking Ctrl+S) survive rebuilds.
      "pi-settings-defaults" = {
        target = "${config.home.homeDirectory}/.pi/agent/settings.defaults.json";
        executable = false;
        text = builtins.toJSON piSettingsDefaults;
      };

      # Enforced template: always takes precedence over ~/.pi/agent/settings.json
      # on activation so core compaction, timeout, retry, privacy, and ranger-1
      # thinking defaults stay consistent across every machine.
      "pi-settings-template" = {
        target = "${config.home.homeDirectory}/.pi/agent/settings.tmpl.json";
        executable = false;
        text = builtins.toJSON piSettingsTemplate;
      };

      # Enforced provider/model definitions for ranger-1 (LiteLLM).
      # Merged into ~/.pi/agent/models.json while preserving other custom providers.
      "pi-models-template" = {
        target = "${config.home.homeDirectory}/.pi/agent/models.tmpl.json";
        executable = false;
        text = builtins.toJSON piModelsTemplate;
      };

      # Seeded MCP defaults: disabled initially to keep startup fast; local
      # toggles via /mcp survive rebuilds.
      "pi-mcp-defaults" = {
        target = "${config.home.homeDirectory}/.pi/agent/mcp.defaults.json";
        executable = false;
        text = ''
          {
            "mcpServers": {
              "devenv": {
                "enabled": false
              },
              "github": {
                "enabled": false
              },
              "terraform": {
                "enabled": false
              },
              "opentofu": {
                "enabled": false
              },
              "nixos": {
                "enabled": false
              }
            }
          }
        '';
      };

      # Enforced MCP server definitions so Nix store paths stay current across rebuilds.
      "pi-mcp-template" = {
        target = "${config.home.homeDirectory}/.pi/agent/mcp.tmpl.json";
        executable = false;
        text = ''
          {
            "$schema": "https://pi.dev/schemas/mcp.schema.json",
            "mcpServers": {
              "devenv": {
                "type": "stdio",
                "command": "${pkgsUnstable.devenv}/bin/devenv",
                "args": [
                  "mcp"
                ],
                "description": "Devenv MCP server for Nix developer environments",
                "timeout": 300
              },
              "github": {
                "type": "stdio",
                "command": "${config.home.homeDirectory}/.local/bin/github-mcp-server-start",
                "args": [],
                "description": "GitHub MCP server for repositories, issues, and pull requests",
                "timeout": 300
              },
              "terraform": {
                "type": "stdio",
                "command": "${config.home.homeDirectory}/.local/bin/terraform-mcp-server-start",
                "args": [],
                "description": "Terraform Registry MCP server",
                "timeout": 300
              },
              "opentofu": {
                "type": "stdio",
                "command": "${config.home.homeDirectory}/.local/bin/opentofu-mcp-server-start",
                "args": [],
                "description": "OpenTofu Registry MCP server",
                "timeout": 300
              },
              "nixos": {
                "type": "stdio",
                "command": "${config.home.homeDirectory}/.local/bin/mcp-nixos-start",
                "args": [],
                "description": "NixOS packages, options, and Home Manager MCP server",
                "timeout": 300
              }
            }
          }
        '';
      };
    };

    # ---------------------------------------------------------------------------
    # Activation script:
    #   1. Three-way JSON merge for ~/.pi/agent/settings.json (defaults * local * enforced)
    #   2. Deep merge for ~/.pi/agent/models.json (cleanly replacing providers."ranger-1")
    #   3. Three-way JSON merge for ~/.pi/agent/mcp.json (defaults * local * enforced)
    # ---------------------------------------------------------------------------
    activation.mergePiSettings =
      lib.hm.dag.entryAfter
        [
          "writeBoundary"
          "retrieveOpnixSecrets"
        ]
        ''
          merge_pi_three_way() {
            local target="$1"
            local defaults="$2"
            local enforced="$3"
            local local_filter="$4"
            local dir
            dir="$(dirname "$target")"

            mkdir -p "$dir"

            local tmp_target
            tmp_target="$(mktemp "$dir/.$(basename "$target").XXXXXX")"
            chmod 600 "$tmp_target"

            if [ -f "$target" ] && [ -s "$target" ] && ${pkgs.jq}/bin/jq -e 'type == "object"' "$target" >/dev/null 2>&1; then
              ${pkgs.jq}/bin/jq -s ".[0] * (.[1] | $local_filter) * .[2]" "$defaults" "$target" "$enforced" > "$tmp_target"
            else
              ${pkgs.jq}/bin/jq -s '.[0] * .[1]' "$defaults" "$enforced" > "$tmp_target"
            fi

            chmod 600 "$tmp_target"
            mv --force "$tmp_target" "$target"
          }

          merge_pi_models() {
            local target="$1"
            local tmpl="$2"
            local dir
            dir="$(dirname "$target")"

            mkdir -p "$dir"

            local tmp_target
            tmp_target="$(mktemp "$dir/.models.json.XXXXXX")"
            chmod 600 "$tmp_target"

            if [ -f "$target" ] && [ -s "$target" ] && ${pkgs.jq}/bin/jq -e 'type == "object"' "$target" >/dev/null 2>&1; then
              # Replace ranger-1 provider cleanly so removed models do not linger, while preserving other providers
              ${pkgs.jq}/bin/jq -s '(.[0] | del(.providers."ranger-1")) * .[1]' "$target" "$tmpl" > "$tmp_target"
            else
              ${pkgs.jq}/bin/jq '.' "$tmpl" > "$tmp_target"
            fi

            chmod 600 "$tmp_target"
            mv --force "$tmp_target" "$target"
          }

          merge_pi_three_way \
            "$HOME/.pi/agent/settings.json" \
            "$HOME/.pi/agent/settings.defaults.json" \
            "$HOME/.pi/agent/settings.tmpl.json" \
            'if (.modelThinkingLevels | type) == "object" then .modelThinkingLevels |= with_entries(select(.key | startswith("ranger-1/") | not)) else . end'

          merge_pi_models \
            "$HOME/.pi/agent/models.json" \
            "$HOME/.pi/agent/models.tmpl.json"

          merge_pi_three_way \
            "$HOME/.pi/agent/mcp.json" \
            "$HOME/.pi/agent/mcp.defaults.json" \
            "$HOME/.pi/agent/mcp.tmpl.json" \
            '.'
        '';

    packages =
      unstablePkgs
      ++ (with pkgs; [
        jq
        github-mcp-server
      ]);
  };
}
