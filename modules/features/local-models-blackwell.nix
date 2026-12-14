{ self, inputs, ... }:
{
  flake.nixosModules.localModelsBlackwell =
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
          cuda_nvml_dev = llmPkgs.cudaPackages_13.cuda_nvml_dev;
          llama-cpp = llmPkgs.llama-cpp.override {
            cudaSupport = true;
            cudaPackages = llmPkgs.cudaPackages_13;
          };
        };
        quant = "UD-Q4_K_XL";
        contextSize = 114688;
        # Keep block 0 and the three-pass loop core (6–17) on the GPU.
        cpuExpertLayers = [
          1
          2
          3
          4
          5
          18
          19
          20
          21
          22
          23
        ];
      };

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
        # Initial tuning points, not measured winners. Hybrid P/E-core CPUs
        # need a thread sweep; using every core can slow CPU expert decoding.
        threads = 8;
        contextSize = 16384;
        flashAttention = "on";
        fitTarget = 1536;
        # First 20/40 MoE blocks keep experts on CPU; later experts use GPU.
        # llama.cpp cannot auto-fit with CPU-expert tensor overrides; the MoE
        # context must be validated against actual free VRAM separately.
        cpuExpertLayers = 20;
        # Near-full-context decode validated above 15 tok/s on 2026-10-16.
        # See local-models/BLACKWELL.md for boundary trials and memory limits.
        modelOverrides = {
          "qwen3.8-27b-abliterated" = modelPin "qwen3.8-27b-abliterated-blackwell" // {
            contextSize = 45056;
            name = "Qwen3.8-27B-Ablit";
          };
          "qwen3.5-9b-abliterated" = modelPin "qwen3.5-9b-abliterated-blackwell" // {
            contextSize = 245760;
            name = "Qwen3.5-9B-Ablit";
          };
          "qwen3.6-35b-a3b-abliterated" = {
            contextSize = 143360;
            name = "Qwen3.6-35B-MoE-Ablit";
          };
          "qwen3.8-27b-coder390-abliterated" = modelPin "qwen3.8-27b-coder390-abliterated" // {
            contextSize = 45056;
            name = "Qwen3.8-27B-Coder-Ablit";
            moe = false;
          };
        };
      };
    };
}
