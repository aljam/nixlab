# Inkling 2 Mini on r730. The service, options and hardening are in
# llama-inference.nix.
import ./llama-inference.nix {
  name = "inkling";
  label = "Inkling";
  modelFile = "Inkling-2-Mini-Unbound-v3-Q4_K_M.gguf";
  port = 8002;

  # Favor GPU 1, which was nearly empty with an even split. This assigns
  # roughly 25% of the model to GPU 0 and 75% to GPU 1, reducing pressure
  # on GPU 0 while using the second P40 more effectively.
  tensorSplit = "1,3";
  conflicts = [
    "qwen-inference.service"
    "nemochonk-inference.service"
  ];

  # Inkling 2 Mini uses the `inkling2_loop` architecture, which requires
  # llama.cpp b12600 or newer. Pin the upstream flake to a compatible release.
  # The upstream default CUDA 13 toolchain no longer supports the P40's Pascal
  # compute capability 6.1, so use CUDA 12.9.
  #
  # The upstream package always builds its bundled web UI, even when
  # `useWebUi` is disabled. Its PWA asset generator attempts to copy a
  # read-only Nix store asset into the build tree and fails in the sandbox.
  # Replace it with an empty output and remove the copy step; the Inkling
  # service needs only the headless llama-server endpoint.
  package =
    { inputs, pkgs, ... }:
    (inputs.llama-cpp.packages.x86_64-linux.cuda.override {
      cudaPackages = pkgs.cudaPackages_12_9;
    }).overrideAttrs
      (old: {
        webui = pkgs.runCommand "inkling-cpp-empty-webui" { } "mkdir -p $out";
        postPatch = "";

        # llama.cpp's CUDA backend includes NVML directly. Add the CUDA 12.9 NVML
        # development headers so `ggml-cuda.cu` can find `nvml.h`.
        buildInputs = (old.buildInputs or [ ]) ++ [
          pkgs.cudaPackages_12_9.cuda_nvml_dev
        ];

        # Target the dual Tesla P40 GPUs (Pascal, compute capability 6.1).
        cmakeFlags = (old.cmakeFlags or [ ]) ++ [
          "-DCMAKE_CUDA_ARCHITECTURES=61"
        ];
      });

  # Inkling 2 Mini is a mixture-of-experts model: the routed experts hold
  # about 94% of the weights. Layers 0 to 5 run once per token. Layers 6 to
  # 17 are a loop core that runs three times per token, so every layer moved
  # past 5 costs three times as much CPU work. Moving weights off the GPUs
  # never raises VRAM use, but it makes each token slower than an all-GPU run.
  # On r730 at 131072 tokens GPU 0 has about 5.7 GiB free, so 3 of the 6
  # layers fit back on it.
  extraOptions = lib: {
    cpuMoeLayers = lib.mkOption {
      type = lib.types.ints.unsigned;
      default = 3;
      description = "Number of leading layers whose mixture-of-experts weights stay in system RAM and run on the CPU (llama-server --n-cpu-moe). 0 keeps every expert on the GPUs.";
    };
  };

  # Keep the routed experts of the first N layers in system RAM so the CPU
  # computes them. Attention, the dense weights and every other layer stay on
  # the GPUs.
  beforeCache =
    { cfg, lib }:
    [
      (lib.escapeShellArgs (
        lib.optionals (cfg.cpuMoeLayers > 0) [
          "--n-cpu-moe"
          (toString cfg.cpuMoeLayers)
        ]
      ))
    ];
}
