# CUDA 12.9 llama.cpp for the dual Tesla P40s (Pascal, compute capability 6.1).
# Used by inkling-inference.nix and nemochonk-inference.nix.
#
# The upstream default CUDA 13 toolchain no longer supports Pascal. The
# bundled web UI PWA asset step fails in the Nix sandbox; these services
# need only the headless llama-server endpoint. llama.cpp's CUDA backend
# includes NVML directly, so the CUDA 12.9 NVML headers are added.
#
# `name` is the empty-web UI derivation prefix (`inkling` ->
# `inkling-cpp-empty-webui`) so each caller keeps its current package.
{
  inputs,
  pkgs,
  name,
}:
(inputs.llama-cpp.packages.x86_64-linux.cuda.override {
  cudaPackages = pkgs.cudaPackages_12_9;
}).overrideAttrs
  (old: {
    webui = pkgs.runCommand "${name}-cpp-empty-webui" { } "mkdir -p $out";
    postPatch = "";

    buildInputs = (old.buildInputs or [ ]) ++ [
      pkgs.cudaPackages_12_9.cuda_nvml_dev
    ];

    cmakeFlags = (old.cmakeFlags or [ ]) ++ [
      "-DCMAKE_CUDA_ARCHITECTURES=61"
    ];
  })
