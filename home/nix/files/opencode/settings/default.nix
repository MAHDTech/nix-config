{
  config,
  pkgs,
  pkgsUnstable,
  lib,
  ...
}:
let
  unstablePkgs = with pkgsUnstable; [
    opencode
    opencode-desktop
  ];

  ranger1 = import ../../../lib/ranger-1.nix { inherit config lib; };

  ranger1Models = lib.listToAttrs (
    map (model: {
      name = model.id;
      value = {
        inherit (model) name;
        capabilities = {
          inherit (model) tools;
          input = [ "text" ] ++ lib.optional model.vision "image";
          output = [ "text" ];
          reasoning = {
            supported = model.reasoning;
            effort = model.supportedReasoningEfforts;
          };
        };
        settings = {
          reasoningEffort = model.defaultReasoningEffort;
        };
        limit = {
          context = model.contextLength;
          output = model.maxOutputTokens;
        };
      };
    }) ranger1.models
  );

  opencodeSettingsTemplate = {
    "$schema" = "https://opencode.ai/config.json";
    autoupdate = false;
    agents = {
      compaction = {
        model = ranger1.compactionModelRef;
      };
    };
    compaction = {
      auto = true;
      buffer = "30%";
      keep = {
        tokens = 20000;
      };
    };
    media = {
      image = {
        auto_resize = true;
        max_width = 1024;
        max_height = 1024;
      };
    };
    plugin = [
      "opencode-wakatime"
    ];
    mcp = {
      devenv = {
        type = "local";
        command = [
          "${pkgsUnstable.devenv}/bin/devenv"
          "mcp"
        ];
        environment = { };
      };
      github = {
        type = "local";
        command = [
          "${config.home.homeDirectory}/.local/bin/github-mcp-server-start"
          "stdio"
        ];
        environment = { };
      };
      terraform = {
        type = "local";
        command = [
          "${config.home.homeDirectory}/.local/bin/terraform-mcp-server-start"
        ];
        environment = { };
      };
      opentofu = {
        type = "local";
        command = [
          "${config.home.homeDirectory}/.local/bin/opentofu-mcp-server-start"
        ];
        environment = { };
      };
      nixos = {
        type = "local";
        command = [
          "${config.home.homeDirectory}/.local/bin/mcp-nixos-start"
        ];
        environment = { };
      };
    };
    disabled_providers = [
      "github-copilot"
      "github-models"
      "huggingface"
    ];
    providers = {
      openrouter = {
        name = "openrouter";
        package = "@openrouter/ai-sdk-provider";
      };
      ${ranger1.providerId} = {
        name = ranger1.providerName;
        package = "@opencode/ai/providers/openai-compatible";
        compatibility = {
          streamUsage = false;
          reasoningField = "reasoning_content";
        };
        settings = {
          baseURL = ranger1.baseUrl;
          apiKey = "{file:${ranger1.litellmMasterKeyPath}}";
          timeout = 1800000;
          headerTimeout = 600000;
          chunkTimeout = 1800000;
        };
        models = ranger1Models;
      };
    };
  };
in
{
  # ---------------------------------------------------------------------------
  # OpenCode Configuration
  # ---------------------------------------------------------------------------
  home = {
    file = {
      # OpenCode Settings Template
      "opencode-settings-template" = {
        target = "${config.home.homeDirectory}/.config/opencode/opencode.tmpl.json";
        executable = false;
        text = builtins.toJSON opencodeSettingsTemplate;
      };

      # OpenCode TUI Themes
      "opencode-tui-config" = {
        target = "${config.home.homeDirectory}/.config/opencode/tui.json";
        executable = false;
        text = ''
          {
            "$schema": "https://opencode.ai/tui.json",
            "theme": "tars_synthwave"
          }
        '';
      };
    };

    # ---------------------------------------------------------------------------
    # Activation script: Deep Merge
    # ---------------------------------------------------------------------------
    activation.mergeOpenCodeSettings =
      lib.hm.dag.entryAfter
        [
          "writeBoundary"
          "retrieveOpnixSecrets"
        ]
        ''
          merge_json() {
            local target="$1"
            local tmpl="$2"
            local dir
            dir="$(dirname "$target")"

            mkdir -p "$dir"

            local tmp_target
            tmp_target="$(mktemp "$dir/.opencode.json.XXXXXX")"
            chmod 600 "$tmp_target"

            if [ -f "$target" ] && [ -s "$target" ] && ${pkgs.jq}/bin/jq -e 'if type == "object" then true else false end' "$target" >/dev/null 2>&1; then
              # Remove legacy v1 agent/provider blocks, stale ranger provider entries, and replace ranger-1 models cleanly
              ${pkgs.jq}/bin/jq -s '(.[0] | del(.agent, .provider, .providers.ranger, .providers."ranger-1".models)) * .[1]' "$target" "$tmpl" > "$tmp_target"
            else
              ${pkgs.jq}/bin/jq '.' "$tmpl" > "$tmp_target"
            fi
            chmod 600 "$tmp_target"
            mv --force "$tmp_target" "$target"
          }

          merge_json "$HOME/.config/opencode/opencode.json" "$HOME/.config/opencode/opencode.tmpl.json"
        '';

    packages =
      unstablePkgs
      ++ (with pkgs; [
        jq
        github-mcp-server
      ]);
  };
}
