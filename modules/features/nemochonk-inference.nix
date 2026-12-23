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
  # `llama-cpp` flake input, pinned to that commit in flake.nix. Shared P40
  # CUDA 12.9 build: modules/features/p40-llama-cpp.nix.
  package =
    { inputs, pkgs, ... }:
    import ./p40-llama-cpp.nix {
      inherit inputs pkgs;
      name = "nemochonk";
    };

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

  # This GGUF's embedded template has no tool support (supports_tools=false),
  # so OpenCode's tools were never shown to the model and turns ended early.
  # nemochonk-chat-template.jinja is the full Mistral v15 template from the
  # unsloth GGUF. It accepts only low, high or max for reasoning effort and
  # raises an error for anything else.
  afterCache = _: [
    "--jinja"
    "--chat-template-file ${./nemochonk-chat-template.jinja}"
    "--reasoning-effort high"
  ];
}
