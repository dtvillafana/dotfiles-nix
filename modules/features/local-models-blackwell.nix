{ self, inputs, ... }:
{
  flake.nixosModules.localModelsBlackwell =
    { pkgs, ... }:
    let
      llmPkgs = import inputs.llm-agents.inputs.nixpkgs {
        inherit (pkgs.stdenv.hostPlatform) system;
        config = pkgs.config;
      };
      qwen = {
        moe = true;
        gpuLayers = "all";
        lazyMode = "on";
        tensorOverrides = [ "per_layer_token_embd=CPU" ];
      };
    in
    {
      # The pinned mainline runtime supports all three architectures.
      imports = [ self.nixosModules.localModels ];

      # The router also discovers GGUFs in its cache. List only the pinned presets.
      systemd.services.local-models.environment.LLAMA_CACHE =
        pkgs.linkFarm "blackwell-empty-model-cache"
          { };

      services.local-models = {
        # Hermes and OpenCode are clients of this router, not competing backends.
        competingServices = [
          "llama-cpp.service"
        ];
        user = "capcu";
        providerName = "Local Blackwell";
        package = llmPkgs.llama-cpp.override {
          cudaSupport = true;
          cudaPackages = llmPkgs.cudaPackages_13;
        };
        threads = 8;
        contextSize = 32768;
        flashAttention = "on";
        fitTarget = 1536;
        # Highest-download abliterated GGUF repositories on 2026-12-15.
        # See local-models/BLACKWELL.md for selection and fit estimates.
        baseModels = {
          "qwen4-35b-a3b-abliterated" = qwen // {
            name = "Qwen4 35B-A3B Abliterated (AtomicChat AD-Q4_K_M)";
            repo = "AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF";
            revision = "4facfd43a2c7e86ceca5197a7a20f86cee0939b5";
            file = "Qwen4-35B-A3B-Uncensored-AD-Q4_K_M-00001-of-00002.gguf";
            shards = {
              "Qwen4-35B-A3B-Uncensored-AD-Q4_K_M-00001-of-00002.gguf" =
                "0348b2cef11d8364a3c24da4ff85bcedda56e1d2bf32a8c6920f3045b107eb82";
              "Qwen4-35B-A3B-Uncensored-AD-Q4_K_M-00002-of-00002.gguf" =
                "4efe6316660dd33f098820555c7f94b5c4d8c895421185b228314be08c8fd651";
            };
            projector = "mmproj-Qwen4-35B-A3B-BF16.gguf";
            projectorHash = "50f12922161be273b5c369663863f9e6f9d64023eaabc367905154fa5a8a7ae1";
            cpuExpertLayers = 26;
          };
          "qwen3.8-flash-next-abliterated" = qwen // {
            name = "Qwen3.8 Flash Next Abliterated (SC117 GSQ-RCO Q2_0)";
            repo = "SC117/Qwen3.8-Flash-Next-GSQ-RCO-abliterated-GGUF";
            revision = "ce215a14b122365549de2d69c5ea480ff32233d6";
            file = "Q2_0/Qwen3.8-Flash-Next-GSQ-RCO-abliterated-Q2_0-00001-of-00002.gguf";
            shards = {
              "Q2_0/Qwen3.8-Flash-Next-GSQ-RCO-abliterated-Q2_0-00001-of-00002.gguf" =
                "1620faf21c845524cbe38dcbbaf850b8d155c2299df05d8b7bfb43b642c4647e";
              "Q2_0/Qwen3.8-Flash-Next-GSQ-RCO-abliterated-Q2_0-00002-of-00002.gguf" =
                "316b46f3a2dbd68c900f43136ab9449f9dcc3725dfd8c794847c204bc161e113";
            };
            projector = "mmproj-Qwen3.8-Flash-Next-BF16.gguf";
            projectorHash = "2e788f8c511d8093c7b43cb87b2fd7e14228340318057f8fb20c86df2efe2355";
            cpuExpertLayers = 40;
          };
          "inkling-2-mini-abliterated" = {
            name = "Inkling 2 Mini Abliterated (AtomicChat AD-Q4_K)";
            repo = "AtomicChat/Inkling-2-Mini-Uncensored-GGUF";
            revision = "2e6b4ff97f7db71b30bf472fb76d7bf66b60f9c8";
            file = "Inkling-2-Mini-Uncensored-AD-Q4_K.gguf";
            hash = "36e99f1f56ca33cb356f19d7e3822938f65af1cde978ad13170238928d4c955f";
            contextSize = 114688;
            moe = true;
            gpuLayers = "all";
            # Keep only the three-pass loop core (6–17) experts on GPU.
            cpuExpertLayers = 0;
            tensorOverrides = [ "^blk\\.([0-5]|1[89]|2[0-3])\\.ffn_(gate_up|up|gate|down)_exps.*=CPU" ];
            sampling = {
              top-p = "1.0";
              top-k = 0;
            };
            requestBody = {
              temperature = 1.0;
              top_p = 1.0;
              top_k = 0;
              min_p = 0.0;
              chat_template_kwargs.reasoning_effort = "high";
            };
          };
        };
      };
    };
}
