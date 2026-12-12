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

  litellmMasterKeyPath =
    config.programs.onepassword-secrets.secretPaths.litellmMasterKey
      or "${config.home.homeDirectory}/.config/litellm/master_key";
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
        text = ''
          {
            "$schema": "https://opencode.ai/config.json",
            "autoupdate": false,
            "compaction": {
              "auto": true,
              "buffer": "30%",
              "keep": {
                "tokens": 20000
              }
            },
            "media": {
              "image": {
                "auto_resize": true,
                "max_width": 1024,
                "max_height": 1024
              }
            },
            "plugin" : [
              "opencode-wakatime"
            ],
            "mcp": {
              "devenv": {
                "type": "local",
                "command": [
                  "${pkgsUnstable.devenv}/bin/devenv",
                  "mcp"
                ],
                "environment": {
                }
              },
              "github": {
                "type": "local",
                "command": [
                  "${config.home.homeDirectory}/.local/bin/github-mcp-server-start",
                  "stdio"
                ],
                "environment": { }
              },
              "terraform": {
                "type": "local",
                "command": [
                  "${config.home.homeDirectory}/.local/bin/terraform-mcp-server-start"
                ],
                "environment": { }
              },
              "opentofu": {
                "type": "local",
                "command": [
                  "${config.home.homeDirectory}/.local/bin/opentofu-mcp-server-start"
                ],
                "environment": { }
              },
              "nixos": {
                "type": "local",
                "command": [
                  "${config.home.homeDirectory}/.local/bin/mcp-nixos-start"
                ],
                "environment": { }
              }
            },
            "disabled_providers": [
              "github-copilot",
              "github-models",
              "huggingface"
            ],
            "providers": {
              "openrouter": {
                "name": "openrouter",
                "package": "@openrouter/ai-sdk-provider"
              },
              "ranger-1": {
                "name": "Ranger 1 (LiteLLM)",
                "package": "@opencode/ai/providers/openai-compatible",
                "compatibility": {
                  "streamUsage": false,
                  "reasoningField": "reasoning_content"
                },
                "settings": {
                  "baseURL": "https://ranger-1.tars-cloud.ai/litellm/v1",
                  "apiKey": "{file:${litellmMasterKeyPath}}",
                  "timeout": 600000
                },
                "models": {
                  "qwen4-35b-a3b": {
                    "name": "Qwen 4 35B A3B",
                    "capabilities": {
                      "tools": true,
                      "input": [
                        "text",
                        "image"
                      ],
                      "output": [
                        "text"
                      ],
                      "reasoning": {
                        "supported": true,
                        "effort": [
                          "none",
                          "low",
                          "high",
                          "xhigh"
                        ]
                      }
                    },
                    "settings": {
                      "reasoningEffort": "xhigh"
                    },
                    "limit": {
                      "context": 262144,
                      "output": 32768
                    }
                  },
                  "qwen4-35b-a3b-q4": {
                    "name": "Qwen 4 35B A3B (Q4)",
                    "capabilities": {
                      "tools": true,
                      "input": [
                        "text",
                        "image"
                      ],
                      "output": [
                        "text"
                      ],
                      "reasoning": {
                        "supported": true,
                        "effort": [
                          "none",
                          "low",
                          "high",
                          "xhigh"
                        ]
                      }
                    },
                    "settings": {
                      "reasoningEffort": "xhigh"
                    },
                    "limit": {
                      "context": 262144,
                      "output": 32768
                    }
                  },
                  "nanbeige4.3-33b": {
                    "name": "Nanbeige 4.3 33B",
                    "capabilities": {
                      "tools": true,
                      "input": [
                        "text"
                      ],
                      "output": [
                        "text"
                      ],
                      "reasoning": {
                        "supported": true,
                        "effort": [
                          "none",
                          "low",
                          "medium",
                          "high"
                        ]
                      }
                    },
                    "settings": {
                      "reasoningEffort": "high"
                    },
                    "limit": {
                      "context": 131072,
                      "output": 32768
                    }
                  },
                  "daisyrose-27b": {
                    "name": "DaisyRose 27B",
                    "capabilities": {
                      "tools": true,
                      "input": [
                        "text",
                        "image"
                      ],
                      "output": [
                        "text"
                      ],
                      "reasoning": {
                        "supported": true,
                        "effort": [
                          "none",
                          "low",
                          "medium",
                          "high",
                          "xhigh"
                        ]
                      }
                    },
                    "settings": {
                      "reasoningEffort": "xhigh"
                    },
                    "limit": {
                      "context": 262144,
                      "output": 32768
                    }
                  }
                }
              }
            }
          }
        '';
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
              # Remove legacy v1 provider block, stale ranger provider entries, and replace ranger-1 models cleanly
              ${pkgs.jq}/bin/jq -s '(.[0] | del(.provider, .providers.ranger, .providers."ranger-1".models)) * .[1]' "$target" "$tmpl" > "$tmp_target"
              mv --force "$tmp_target" "$target"
            else
              cp --force "$tmpl" "$target"
              rm -f "$tmp_target"
            fi
            chmod 600 "$target"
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
