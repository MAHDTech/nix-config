---
name: ranger-1
description: Manage the Ranger 1 LiteLLM catalog, reasoning ladders, and OpNix secret wiring across OpenCode, Pi, Goose, and Zed. Use when updating Ranger 1 models.
---

# Ranger 1 model catalog

All Ranger 1 (`https://ranger-1.tars-cloud.ai/litellm`) model definitions,
defaults, and OpNix secret lookups live in `home/nix/lib/ranger-1.nix`.
Every harness reads from that catalog so models, context windows, vision flags,
and reasoning ladders stay in sync.

## Architecture and consumers

- `home/nix/lib/ranger-1.nix` (single source of truth): defines `providerId`,
  `litellmHost`, `baseUrl`, `litellmMasterKeyPath`, `defaultModel`, `models`,
  and build-time assertions.
- `home/nix/secrets/opnix.nix` (secret source): fetches
  `op://machines/LiteLLM/master_key` once to `~/.config/litellm/master_key`
  (`0600`).
- `home/nix/files/opencode/settings/default.nix` (OpenCode v2): generates
  `providers."ranger-1".models`. Leaves `agents.compaction.model` unset so
  compaction uses the active session model. Reads the OpNix key directly via
  `{file:...}`.
- `home/nix/files/pi/settings/default.nix` (Pi coding agent): generates
  `defaultModel`, `defaultThinkingLevel`, `modelThinkingLevels`, and
  `providers."ranger-1".models` with `thinkingLevelMap`. Reads the OpNix key
  via `!cat`.
- `home/nix/files/goose/settings/default.nix` (Goose CLI): discovers models
  dynamically via LiteLLM `model/info`. Uses `defaultModel`, `litellmHost`,
  `defaultContextLength`, and generated model comments. Syncs the OpNix key
  into `~/.config/goose/secrets.yaml` (`0600`).
- `home/nix/programs/zed/settings/default.nix` (Zed editor): generates
  `language_models.openai_compatible."ranger-1".available_models` and wires
  `default_model`, `inline_assistant_model`, `commit_message_model`, and
  `thread_summary_model` to `defaultModel`. Wraps `zeditor` on Linux to export
  `RANGER_1_API_KEY` from the OpNix key file at launch.

## Procedure for adding, updating, or removing models

### 1. Audit for new harnesses

Search the repository for any harness that references Ranger 1 or LiteLLM
directly instead of importing `home/nix/lib/ranger-1.nix`:

```bash
rg -i "ranger[-_]?1|tars-cloud\.ai/litellm|litellmMasterKey" -l --hidden --glob '!.git' --glob '!project-words.txt'
```

Wire any newly discovered harness to `home/nix/lib/ranger-1.nix` and add it to
the consumer list above.

### 2. Edit `home/nix/lib/ranger-1.nix`

Update `models` (and `defaultModel` if changed). Every model entry declares:

- `id`: Exact LiteLLM model ID served by Ranger 1.
- `name`: Display name shown in model pickers.
- `contextLength`: Exact served context window configured on Ranger 1's
  LiteLLM / llama-swap server (not the model's theoretical native max). Verify
  every model's `context_length` against the server spec before editing.
- `maxOutputTokens`: Output ceiling for OpenCode, Pi, and Zed. Must stay within
  OpenCode's 30% compaction buffer (`maxOutputTokens <= floor(contextLength * 0.30)`,
  enforced by a Nix assertion: `65536` for 256K+ models, `32768` for 128K-200K
  models).
- `vision`: `true` for multimodal models (`["text", "image"]` + 1024x1024 resize
  in Pi); `false` for text-only models (`["text"]`, no `inputLimits` in Pi).
- `tools`: `true` when function/tool calling is supported.
- `reasoning`: `true` for thinking models.
- `defaultReasoningEffort`: Server-side default; must appear in
  `supportedReasoningEfforts` (enforced by a Nix assertion).
- `supportedReasoningEfforts`: Exact OpenAI `reasoning_effort` ladder accepted
  by the model's chat template (for example `["none" "low" "high" "xhigh"]`,
  `["none" "low" "medium" "xhigh"]`, or `["none" "high"]`).

Invariants to preserve:

- Expose only levels the model template accepts. Qwen4 llama.cpp rejects
  `"medium"`; Qwen3.8 uses `none`/`low`/`medium`/`xhigh`; Muse Glimmer 1.5 uses
  `low`/`medium`/`high`/`xhigh` (no `none`); Mistral 5 Nano uses
  `low`/`high`/`max` (no `none`); Gemma 4, Laguna S 2.1, and Nemotron Cascade 3
  are binary (`none`/`high`); Inkling 2 Mini supports `none` through `max`;
  always-on thinking models without a template effort toggle (such as Flint)
  expose only `["high"]`.
- Leave `agents.compaction.model` unset in OpenCode so compaction runs on the
  active session model instead of forcing a llama-swap GPU model reload.
- Because Ranger 1 models share one GPU pool and hot-swap on demand, keep Zed's
  `default_model`, `inline_assistant_model`, `commit_message_model`, and
  `thread_summary_model` aligned with `defaultModel` unless asked to split them.
- Keep Goose omitting `reasoning_effort` so LiteLLM applies each model's
  server-side default.
- Update Goose's `GOOSE_AUTO_COMPACT_TOKEN_LIMIT` if `defaultModel` moves to a
  model with a smaller `contextLength` than `262144`.

### 3. Harness-specific rules

- **Pi (`thinkingLevelMap`)**: `mkPiThinkingLevelMap` maps `off` to `"none"`
  when `"none"` is supported, and sets unsupported levels among
  `off`/`minimal`/`low`/`medium`/`high`/`xhigh`/`max` to `null`. Omitted keys
  in `off`-`high` fall back to provider defaults; `null` hides them from
  `/thinking` (including `off: null` for always-on thinking models).
- **Zed (`openai_compatible`)**: `max_tokens` is the context window and
  `max_output_tokens` is the output limit. Keep `interleaved_reasoning = true`
  for reasoning models so Zed replays `reasoning_content`. Provider ID
  `"ranger-1"` maps to `RANGER_1_API_KEY`.
- **OpenCode (`opencode.tmpl.json`)**: keep `compatibility.streamUsage = true`
  so streamed responses report exact token usage. `mergeOpenCodeSettings`
  deletes `.providers."ranger-1".models` and `.agents.compaction` before merging
  so removed models and legacy pinned compaction overrides do not linger.
- **Pi (`models.tmpl.json` and `settings.tmpl.json`)**: keep
  `compat.supportsUsageInStreaming = true` (disabling it zeroes token usage and
  can cause Pi's fallback char estimator to mis-clamp `max_tokens` during long
  sessions). `mergePiSettings` deletes `.providers."ranger-1"` and strips
  `ranger-1/*` keys from `modelThinkingLevels` before merging so removed models
  do not linger.

### 4. Verify all four harnesses and repo checks

Run every check below before reporting completion:

1. Evaluate all four Nix modules (`opencode`, `pi`, `goose`, `zed`) and confirm
   their rendered models match `home/nix/lib/ranger-1.nix` in count, IDs, names,
   context lengths, vision flags, default efforts, and effort ladders.
2. Parse rendered Goose YAML with `yq eval '.'`.
3. Run `pi --list-models ranger-1` against a temporary `PI_CODING_AGENT_DIR`
   holding the rendered Pi files and confirm every model shows the expected
   context, thinking, and image flags.
4. Run `opencode models --standalone` against a temporary `XDG_CONFIG_HOME`
   holding the rendered OpenCode config and confirm every `ranger-1/<id>` loads.
5. Run `prek` on every touched file:

```bash
prek run --files \
  home/nix/lib/ranger-1.nix \
  home/nix/files/opencode/settings/default.nix \
  home/nix/files/pi/settings/default.nix \
  home/nix/files/goose/settings/default.nix \
  home/nix/programs/zed/settings/default.nix
```

If `cspell` rejects new model family or quantization tokens, add them to
`project-words.txt` and re-run `prek`.

Done when all four Nix modules evaluate with zero assertion errors,
`pi --list-models ranger-1` and `opencode models --standalone` list every
catalog model accurately, `yq` parses Goose YAML cleanly, and `prek run` exits 0
on all changed files.
