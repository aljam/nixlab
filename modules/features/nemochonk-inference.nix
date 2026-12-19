# NemoChonk Nano 95B-A7B on r730. The service, options and hardening are in
# llama-inference.nix.
import ./llama-inference.nix {
  name = "nemochonk";
  label = "NemoChonk";
  user = "nemochonk";

  # MXFP4_MOE build, two shards in a subfolder of /var/lib/nemochonk-inference
  # (the torrent layout). llama.cpp loads the second shard from the first.
  modelFile = "NemoChonk-Nano-95B-A7B-Preview-Uncensored-MXFP4_MOE/NemoChonk-Nano-95B-A7B-Preview-Uncensored-MXFP4_MOE-00001-of-00002.gguf";
  port = 8004;
  tensorSplit = "1,1";
  conflicts = [
    "qwen-inference.service"
    "inkling-inference.service"
  ];

  # The `nemochonk` architecture landed in llama.cpp commit 80ca635e (Dec 17
  # 2026), which is newer than nixpkgs' llama-cpp, so build from the
  # `llama-cpp` flake input, pinned to that commit in flake.nix. Same P40
  # build as inkling-inference.nix: CUDA 12.9 (the default CUDA 13 toolchain
  # no longer supports Pascal compute capability 6.1), an empty web UI (its
  # PWA asset step fails in the Nix sandbox and the service needs only the
  # headless endpoint), and the NVML headers that ggml-cuda.cu includes.
  package =
    { inputs, pkgs, ... }:
    (inputs.llama-cpp.packages.x86_64-linux.cuda.override {
      cudaPackages = pkgs.cudaPackages_12_9;
    }).overrideAttrs
      (old: {
        webui = pkgs.runCommand "nemochonk-cpp-empty-webui" { } "mkdir -p $out";
        postPatch = "";

        buildInputs = (old.buildInputs or [ ]) ++ [
          pkgs.cudaPackages_12_9.cuda_nvml_dev
        ];

        cmakeFlags = (old.cmakeFlags or [ ]) ++ [
          "-DCMAKE_CUDA_ARCHITECTURES=61"
        ];
      });

  # 95B total, about 7B active. The 53 GB MXFP4 file does not fit in 48 GB of
  # VRAM with a KV cache, so keep the routed experts of the first N layers in
  # system RAM. Lower it until VRAM is nearly full.
  extraOptions = lib: {
    cpuMoeLayers = lib.mkOption {
      type = lib.types.ints.unsigned;
      default = 8;
      description = "Number of leading layers whose mixture-of-experts weights stay in system RAM and run on the CPU (llama-server --n-cpu-moe). 0 keeps every expert on the GPUs.";
    };
  };

  afterModel = _: [ "--alias nemochonk-local" ];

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

  # `low` made agent turns end after a sentence or two (journal: 54-570 token
  # generations, truncated = 0). Lower it back if replies get too slow.
  afterCache = _: [
    "--jinja"
    "--reasoning-effort medium"
  ];
}
