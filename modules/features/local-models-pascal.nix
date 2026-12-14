{ self, inputs, ... }:
{
  flake.nixosModules.localModelsPascal =
    { pkgs, ... }:
    let
      modelPin = import ./local-models/_model-pin.nix inputs._meta;
      llmPkgs = import inputs.llm-agents.inputs.nixpkgs {
        inherit (pkgs.stdenv.hostPlatform) system;
        config = pkgs.config;
      };
    in
    {
      imports = [
        self.nixosModules.localModels
        self.nixosModules.localModelsInkling
      ];

      services.local-inkling = {
        package = pkgs.callPackage ../../packages/llama-cpp-inkling.nix {
          inherit (inputs) llama-cpp-inkling-src;
          cuda_nvml_dev = llmPkgs.cudaPackages_12.cuda_nvml_dev;
          llama-cpp = llmPkgs.llama-cpp.override {
            cudaSupport = true;
            cudaPackages = llmPkgs.cudaPackages_12;
          };
        };
        quant = "UD-Q3_K_XL";
        # Start conservatively: GPU attention, CPU experts, no swap/oversubscription.
        cpuExpertLayers = [
          0
          1
          2
          3
          4
          5
          6
          7
          8
          9
          10
          11
          12
          13
          14
          15
          16
          17
          18
          19
          20
          21
          22
          23
        ];
        contextSize = 16384;
      };

      services.local-models = {
        package = pkgs.callPackage ../../packages/llama-cpp-k2.nix {
          inherit ((import ../../.tack { inherit pkgs; })._patched) llama-cpp-k2-src;
          llama-cpp = llmPkgs.llama-cpp.override {
            cudaSupport = true;
            cudaPackages = llmPkgs.cudaPackages_12;
          };
        };
        # Keep desktop headroom while testing real agent workloads.
        cpuExpertLayers = 35;
        # Per-host tuning; keep the Blackwell profile and shared defaults separate.
        modelOverrides = {
          # Independent Candor weight edit; replaces the unreliable Heretic variant.
          "k2-horizon-7b-abliterated" = modelPin "k2-horizon-7b-abliterated" // {
            name = "K2 Horizon 7B Candor Uncensored (dense, experimental)";
            moe = false;
            # Fit layers automatically, preserving desktop headroom and context.
            contextSize = 16384;
            fitTarget = 2304;
            logVerbosity = 4;
            # Retain the full K2 tool template; Candor compatibility is unvalidated.
            chatTemplate = inputs.k2-horizon-7b-chat-template;
            requestBody = {
              temperature = 1.0;
              top_p = 0.95;
              chat_template_kwargs.reasoning_effort = "high";
            };
          };
          # Most-downloaded matching abliterated GGUF on 2026-10-18 (10,696/month).
          "k2-horizon-mova-36b-a4b-abliterated" = modelPin "k2-horizon-mova-36b-a4b-abliterated" // {
            name = "K2 Horizon MoVA 36B-A4B Abliterated (MoE, experimental)";
            moe = true;
            # Accepted 32K profile: FFN experts in RAM, dense layers on GPU.
            cpuExpertLayers = null;
            contextSize = 32768;
            # CPU overrides disable fitting; keep the measured explicit split.
            gpuLayers = 49;
            # K2 value experts are not matched by --cpu-moe. Keep blocks 3..26
            # on CPU (24 expert-bearing blocks), the remaining value experts on GPU.
            tensorOverrides = [
              "^blk\\.(3|4|5|6|7|8|9|10|11|12|13|14|15|16|17|18|19|20|21|22|23|24|25|26)\\.attn_v_exps\\.weight=CPU"
            ];
            flashAttention = "on";
            cacheTypeK = "q4_0";
            cacheTypeV = "q4_0";
            logVerbosity = 4;
            requestBody = {
              temperature = 1.0;
              top_p = 0.95;
              # Low effort emitted unparsed tool markup in the agent comparison.
              chat_template_kwargs.reasoning_effort = "high";
            };
          };
          # Agentic trials use extra fitting headroom for the live desktop.
          "qwen3.5-9b-abliterated" = {
            contextSize = 16384;
            fitTarget = 2304;
            logVerbosity = 4;
            # Compare the deployed sampler against the greedy pilot's repair loop.
            requestBody.temperature = 1.0;
            requestBody.chat_template_kwargs.enable_thinking = false;
          };
          # Keep starting 64K context; placement is a nonqualifying safe fallback.
          "qwen3.6-35b-a3b-abliterated" = {
            contextSize = 65536;
            flashAttention = "on";
            cacheTypeK = "q8_0";
            cacheTypeV = "q8_0";
            logVerbosity = 4;
            requestBody.temperature = 0.0;
          };
          "qwen3.8-27b-abliterated" = {
            contextSize = 32768;
            logVerbosity = 4;
            # Mixed attention/FFN placement trial; verify real allocation at load.
            gpuLayers = 36;
            cpuFfnLayers = 60;
            # This model's template otherwise defaults to xhigh reasoning.
            requestBody.chat_template_kwargs.reasoning_effort = "low";
            requestBody.chat_template_kwargs.enable_thinking = false;
            requestBody.temperature = 0.0;
          };
        };
      };
    };
}
