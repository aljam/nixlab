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

  # The model card builds llama.cpp at 80ca635e or newer for the `nemochonk`
  # architecture. Same P40 build as qwen-inference.nix (CUDA 12.9, sm_61).
  # Check that the nixpkgs llama-cpp is new enough before enabling.
  package =
    { pkgs, ... }:
    (pkgs.llama-cpp.override {
      cudaSupport = true;
      cudaPackages = pkgs.cudaPackages_12_9;
    }).overrideAttrs
      (old: {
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

  afterCache = _: [
    "--jinja"
    "--reasoning-effort low"
  ];
}
