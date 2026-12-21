{
  config,
  lib,
}:
let
  providerId = "ranger-1";
  providerName = "Ranger 1 (LiteLLM)";
  litellmHost = "https://ranger-1.tars-cloud.ai/litellm/";
  baseUrl = "${litellmHost}v1";

  litellmMasterKeyPath =
    config.programs.onepassword-secrets.secretPaths.litellmMasterKey
      or "${config.home.homeDirectory}/.config/litellm/master_key";

  defaultModel = "qwen4-35b-a3b";

  # Shared Ranger 1 (LiteLLM -> llama-swap) model catalog consumed by OpenCode,
  # Pi, Goose, and Zed. Keep supportedReasoningEfforts exact so harnesses never
  # expose effort levels rejected by a model's chat template.
  models = [
    {
      id = "qwen4-35b-a3b";
      name = "Qwen4 35B-A3B (UD-Q8_K_XL)";
      contextLength = 262144;
      maxOutputTokens = 65536;
      vision = true;
      tools = true;
      reasoning = true;
      defaultReasoningEffort = "high";
      supportedReasoningEfforts = [
        "none"
        "low"
        "high"
        "xhigh"
      ];
    }
    {
      id = "qwen4-35b-a3b-q4";
      name = "Qwen4 35B-A3B Q4 (UD-Q4_K_XL)";
      contextLength = 262144;
      maxOutputTokens = 65536;
      vision = true;
      tools = true;
      reasoning = true;
      defaultReasoningEffort = "high";
      supportedReasoningEfforts = [
        "none"
        "low"
        "high"
        "xhigh"
      ];
    }
    {
      id = "qwen4-35b-a3b-radiance";
      name = "Qwen4 35B-A3B Radiance (IQ8R-V4+DF2)";
      contextLength = 262144;
      maxOutputTokens = 65536;
      vision = true;
      tools = true;
      reasoning = true;
      defaultReasoningEffort = "high";
      supportedReasoningEfforts = [
        "none"
        "low"
        "high"
        "xhigh"
      ];
    }
    {
      id = "qwen4-35b-a3b-radiance-q4";
      name = "Qwen4 35B-A3B Radiance Q4 (IQ4R-L-V4+DF2)";
      contextLength = 262144;
      maxOutputTokens = 65536;
      vision = true;
      tools = true;
      reasoning = true;
      defaultReasoningEffort = "high";
      supportedReasoningEfforts = [
        "none"
        "low"
        "high"
        "xhigh"
      ];
    }
    {
      id = "mistral-5-nano-radiance";
      name = "Mistral 5 Nano 95B-A7B Radiance (IQ8R-RTN+MTP)";
      contextLength = 1048576;
      maxOutputTokens = 65536;
      vision = true;
      tools = true;
      reasoning = true;
      defaultReasoningEffort = "high";
      supportedReasoningEfforts = [
        "low"
        "high"
        "max"
      ];
    }
    {
      id = "mistral-5-nano-uncensored-radiance";
      name = "Mistral 5 Nano 95B-A7B Uncensored Radiance (IQ8R-RTN+MTP)";
      contextLength = 1048576;
      maxOutputTokens = 65536;
      vision = true;
      tools = true;
      reasoning = true;
      defaultReasoningEffort = "high";
      supportedReasoningEfforts = [
        "low"
        "high"
        "max"
      ];
    }
    {
      id = "muse-glimmer-1.5-30b-radiance";
      name = "Muse Glimmer 1.5 30B Radiance (IQ8R+DFlash2)";
      contextLength = 262144;
      maxOutputTokens = 65536;
      vision = true;
      tools = true;
      reasoning = true;
      defaultReasoningEffort = "xhigh";
      supportedReasoningEfforts = [
        "low"
        "medium"
        "high"
        "xhigh"
      ];
    }
    {
      id = "nemotron-cascade-3-30b-a3b-radiance";
      name = "Nemotron Cascade 3 30B-A3B Abliterated Radiance (Q8_0)";
      contextLength = 262144;
      maxOutputTokens = 65536;
      vision = false;
      tools = true;
      reasoning = true;
      defaultReasoningEffort = "high";
      supportedReasoningEfforts = [
        "none"
        "high"
      ];
    }
    {
      id = "qwen3.8-next-flash-radiance";
      name = "Qwen3.8 Flash Next Radiance (IQR-V4+MTP)";
      contextLength = 200000;
      maxOutputTokens = 32768;
      vision = true;
      tools = true;
      reasoning = true;
      defaultReasoningEffort = "xhigh";
      supportedReasoningEfforts = [
        "none"
        "low"
        "medium"
        "xhigh"
      ];
    }
    {
      id = "qwen3.8-27b-radiance";
      name = "Qwen3.8 27B Radiance (IQ8R-V4+DF2)";
      contextLength = 200000;
      maxOutputTokens = 32768;
      vision = true;
      tools = true;
      reasoning = true;
      defaultReasoningEffort = "xhigh";
      supportedReasoningEfforts = [
        "none"
        "low"
        "medium"
        "xhigh"
      ];
    }
    {
      id = "inkling-2-mini-radiance";
      name = "Inkling 2 Mini Radiance (IQ4R-V4+DF2)";
      contextLength = 200000;
      maxOutputTokens = 32768;
      vision = true;
      tools = true;
      reasoning = true;
      defaultReasoningEffort = "high";
      supportedReasoningEfforts = [
        "none"
        "minimal"
        "low"
        "medium"
        "high"
        "xhigh"
        "max"
      ];
    }
    {
      id = "muse-glimmer-30b-radiance";
      name = "Muse Glimmer 30B Radiance (IQ8R+DFlash)";
      contextLength = 131072;
      maxOutputTokens = 32768;
      vision = true;
      tools = true;
      reasoning = true;
      defaultReasoningEffort = "high";
      supportedReasoningEfforts = [
        "none"
        "low"
        "medium"
        "high"
        "xhigh"
      ];
    }
    {
      id = "gemma4-26b-a4b-radiance";
      name = "Gemma 4 26B-A4B Radiance (I8+DFlash)";
      contextLength = 131072;
      maxOutputTokens = 32768;
      vision = false;
      tools = true;
      reasoning = true;
      defaultReasoningEffort = "high";
      supportedReasoningEfforts = [
        "none"
        "high"
      ];
    }
    {
      id = "flint-radiance";
      name = "Recursive Flint Radiance (IQ8R)";
      contextLength = 131072;
      maxOutputTokens = 32768;
      vision = false;
      tools = true;
      reasoning = true;
      defaultReasoningEffort = "high";
      supportedReasoningEfforts = [
        "high"
      ];
    }
    {
      id = "laguna-s2.1-radiance";
      name = "Laguna S 2.1 Radiance (IQ4R-V4+DFlash)";
      contextLength = 131072;
      maxOutputTokens = 32768;
      vision = false;
      tools = true;
      reasoning = true;
      defaultReasoningEffort = "high";
      supportedReasoningEfforts = [
        "none"
        "high"
      ];
    }
  ];

  validatedModels = map (
    model:
    assert lib.assertMsg (builtins.elem model.defaultReasoningEffort model.supportedReasoningEfforts)
      "ranger-1: model '${model.id}' defaultReasoningEffort '${model.defaultReasoningEffort}' is not in supportedReasoningEfforts";
    assert lib.assertMsg (
      model.contextLength > 0
    ) "ranger-1: model '${model.id}' contextLength must be positive";
    assert lib.assertMsg (model.maxOutputTokens * 10 <= model.contextLength * 3)
      "ranger-1: model '${model.id}' maxOutputTokens (${toString model.maxOutputTokens}) exceeds OpenCode's 30% compaction buffer for contextLength ${toString model.contextLength}";
    model
  ) models;

  findModel =
    id:
    lib.findFirst (
      m: m.id == id
    ) (throw "ranger-1: model '${id}' not found in catalog") validatedModels;

  defaultModelSpec = findModel defaultModel;

  # Map Pi thinking levels (off/minimal/low/medium/high/xhigh/max) to OpenAI
  # reasoning_effort strings, hiding unsupported levels with null.
  mkPiThinkingLevelMap =
    efforts:
    let
      has = effort: builtins.elem effort efforts;
    in
    {
      off = if has "none" then "none" else null;
      minimal = if has "minimal" then "minimal" else null;
      low = if has "low" then "low" else null;
      medium = if has "medium" then "medium" else null;
      high = if has "high" then "high" else null;
      xhigh = if has "xhigh" then "xhigh" else null;
      max = if has "max" then "max" else null;
    };
in
{
  inherit
    providerId
    providerName
    litellmHost
    baseUrl
    litellmMasterKeyPath
    defaultModel
    mkPiThinkingLevelMap
    ;

  models = validatedModels;
  defaultContextLength = defaultModelSpec.contextLength;
  defaultThinkingLevel =
    if defaultModelSpec.defaultReasoningEffort == "none" then
      "off"
    else
      defaultModelSpec.defaultReasoningEffort;
}
