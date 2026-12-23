# Qwen4 on r730. The service, options and hardening are in llama-inference.nix.
import ./llama-inference.nix {
  name = "qwen";
  label = "Qwen4";
  modelFile = "Qwen4-35B-A3B-OBLITERATED-Q4_K_M.gguf";
  port = 8003;
  tensorSplit = "1,1";
  conflicts = [
    "inkling-inference.service"
    "nemochonk-inference.service"
  ];

  # Qwen4 needs llama.cpp b12969 or newer. The nixpkgs package is newer than
  # that, but its CUDA toolchain target list does not include the P40's Pascal
  # compute capability 6.1, so pin the CUDA 12.9 package set and target sm_61.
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

  afterModel = _: [ "--alias qwen4-local" ];
  afterCache = _: [
    "--jinja"
    "--temp 1.0"
    "--top-p 0.95"
    "--top-k 20"
    "--min-p 0.0"
  ];
}
