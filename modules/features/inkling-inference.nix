{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.modules.features.inklingInference;

  # Inkling 2 Mini uses the `inkling2_loop` architecture, which requires
  # llama.cpp b12600 or newer. Pin the upstream flake to a compatible release.
  # The upstream default CUDA 13 toolchain no longer supports the P40's Pascal
  # compute capability 6.1, so use CUDA 12.9.
  llamaCppCudaBase = inputs.llama-cpp.packages.x86_64-linux.cuda.override {
    cudaPackages = pkgs.cudaPackages_12_9;
  };

  # The upstream package always builds its bundled web UI, even when
  # `useWebUi` is disabled. Its PWA asset generator attempts to copy a
  # read-only Nix store asset into the build tree and fails in the sandbox.
  # Replace it with an empty output and remove the copy step; the Inkling
  # service needs only the headless llama-server endpoint.
  llamaCppCuda = llamaCppCudaBase.overrideAttrs (old: {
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

  cacheArgs =
    lib.optionals (cfg.cacheTypeK != "f16") [
      "--cache-type-k"
      cfg.cacheTypeK
    ]
    ++ lib.optionals (cfg.cacheTypeV != "f16") [
      "--cache-type-v"
      cfg.cacheTypeV
    ];

  # Keep the routed experts of the first N layers in system RAM so the CPU
  # computes them. Attention, the dense weights and every other layer stay on
  # the GPUs.
  cpuMoeArgs = lib.optionals (cfg.cpuMoeLayers > 0) [
    "--n-cpu-moe"
    (toString cfg.cpuMoeLayers)
  ];

  startScript = pkgs.writeShellScript "inkling-inference-start" ''
    exec ${cfg.package}/bin/llama-server \
      --host ${lib.escapeShellArg cfg.host} \
      --port ${toString cfg.port} \
      --model ${lib.escapeShellArg cfg.modelPath} \
      --ctx-size ${toString cfg.contextLength} \
      --parallel ${toString cfg.parallelSlots} \
      --kv-unified \
      --n-gpu-layers ${toString cfg.gpuLayers} \
      --split-mode layer \
      --tensor-split ${lib.escapeShellArg cfg.tensorSplit} \
      ${lib.escapeShellArgs cpuMoeArgs} \
      ${lib.escapeShellArgs cacheArgs} \
      ${
        lib.optionalString (cfg.apiKeyFile != null) "--api-key-file ${lib.escapeShellArg cfg.apiKeyFile}"
      } \
      ${lib.escapeShellArgs cfg.extraArgs}
  '';

  clientRule = ip: ''
    ip saddr ${ip} tcp dport ${toString cfg.port} accept comment "Inkling inference client"
  '';
in
{
  options.modules.features.inklingInference = {
    enable = lib.mkEnableOption "Inkling local inference server using llama.cpp";

    package = lib.mkOption {
      type = lib.types.package;
      default = llamaCppCuda;
      description = "CUDA-enabled llama.cpp package used to provide llama-server.";
    };

    modelPath = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/inkling-inference/Inkling-2-Mini-Unbound-v3-Q4_K_M.gguf";
      description = "Absolute path to the Inkling GGUF model file.";
    };

    host = lib.mkOption {
      type = lib.types.str;
      default = "192.168.1.3";
      description = "LAN address for llama-server to listen on.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 8002;
      description = "TCP port for llama-server to listen on.";
    };

    allowedClients = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Source IP addresses allowed to reach the Inkling inference API.";
    };

    # Use 128K context. Measured after the 96K step (docs/code-reviews/
    # 2026-12-04-inkling-context-96k.md): the P40s used 15.0 GiB and 18.7 GiB,
    # and each extra 1,000 tokens added about 0.10 GiB to GPU 0 and 0.11 GiB to
    # GPU 1. Extending that line to 131072 tokens gives about 18.3 GiB and
    # 22.2 GiB, leaving about 1.8 GiB free on GPU 1
    # (docs/code-reviews/2026-12-04-inkling-context-128k.md). Lower it to 98304
    # if the unit fails to start with a CUDA out-of-memory error.
    contextLength = lib.mkOption {
      type = lib.types.int;
      default = 131072;
      description = "Context window size in tokens.";
    };

    # `--ctx-size` is the whole KV cache. Without `--kv-unified`, llama-server
    # gives each slot an equal share, so two slots would each get half of
    # contextLength. With it, the slots share one pool of contextLength tokens
    # and a single prompt can still use all of it while the others are idle.
    # The pool is not larger, so the active prompts together must fit in it.
    parallelSlots = lib.mkOption {
      type = lib.types.ints.positive;
      default = 2;
      description = "Number of prompts llama-server works on at once (--parallel). Extra requests wait in a queue. All slots share the contextLength token KV pool (--kv-unified).";
    };

    cacheTypeK = lib.mkOption {
      type = lib.types.str;
      default = "q8_0";
      example = "f16";
      description = "llama.cpp KV cache data type for keys.";
    };

    cacheTypeV = lib.mkOption {
      type = lib.types.str;
      default = "q8_0";
      example = "f16";
      description = "llama.cpp KV cache data type for values.";
    };

    gpuLayers = lib.mkOption {
      type = lib.types.int;
      default = 999;
      description = "Number of model layers to offload to GPU.";
    };

    # Favor GPU 1, which was nearly empty with an even split. This assigns
    # roughly 25% of the model to GPU 0 and 75% to GPU 1, reducing pressure
    # on GPU 0 while using the second P40 more effectively.
    tensorSplit = lib.mkOption {
      type = lib.types.str;
      default = "1,3";
      description = "Relative VRAM allocation across CUDA devices.";
    };

    # Inkling 2 Mini is a mixture-of-experts model: the routed experts hold
    # about 94% of the weights. Layers 0 to 5 run once per token. Layers 6 to
    # 17 are a loop core that runs three times per token, so every layer moved
    # past 5 costs three times as much CPU work. Moving weights off the GPUs
    # never raises VRAM use, but it makes each token slower than an all-GPU run.
    # On r730 at 131072 tokens GPU 0 has about 5.7 GiB free, so 3 of the 6
    # layers fit back on it (see docs/code-reviews/2026-12-04-inkling-cpu-moe-3-layers.md).
    cpuMoeLayers = lib.mkOption {
      type = lib.types.ints.unsigned;
      default = 3;
      description = "Number of leading layers whose mixture-of-experts weights stay in system RAM and run on the CPU (llama-server --n-cpu-moe). 0 keeps every expert on the GPUs.";
    };

    apiKeyFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = "/run/secrets/inkling_api_key";
      description = "Path to a file containing the llama-server API key. llama.cpp reads the key directly from this file.";
    };

    extraArgs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Additional llama-server arguments.";
    };
  };

  config = lib.mkIf cfg.enable {
    networking.firewall.extraInputRules = lib.concatMapStrings clientRule cfg.allowedClients;

    users.users.inkling-inference = {
      isSystemUser = true;
      group = "inkling-inference";
      extraGroups = [ "video" ];
      description = "Inkling llama.cpp inference service";
    };

    users.groups.inkling-inference = { };

    sops.secrets.inkling_api_key = lib.mkIf (cfg.apiKeyFile != null) {
      sopsFile = ../../secrets/common.yaml;
      format = "yaml";
      key = "inkling_api_key";
      path = cfg.apiKeyFile;
      owner = "inkling-inference";
      group = "inkling-inference";
      restartUnits = [ "inkling-inference.service" ];
    };

    roles.security.systemdHardenedServices = [ "inkling-inference" ];

    systemd.services.inkling-inference = {
      description = "Inkling local inference server";
      wantedBy = [ "multi-user.target" ];
      after = [ "network.target" ];

      serviceConfig = {
        Type = "simple";
        User = "inkling-inference";
        Group = "inkling-inference";
        StateDirectory = "inkling-inference";

        ExecStartPre = [
          "${pkgs.coreutils}/bin/test -f ${lib.escapeShellArg cfg.modelPath}"
        ];

        ExecStart = "${startScript}";

        Restart = "on-failure";
        RestartSec = "5s";
        TimeoutStartSec = "15min";

        # The shared baseline (`roles.security.systemdHardenedServices`, set
        # below) supplies NoNewPrivileges, PrivateTmp, ProtectSystem=strict,
        # ProtectHome, ProtectKernel*, ProtectControlGroups, ProtectClock,
        # ProtectHostname, ProtectProc, RestrictSUIDSGID, RestrictRealtime,
        # LockPersonality, and UMask=0077. Only the GPU exceptions and
        # llama-server specific limits are declared here.

        # The CUDA driver needs the host's NVIDIA device nodes.
        PrivateDevices = false;
        # llama.cpp's NVML support reads /proc/driver/nvidia, which the
        # baseline's ProcSubset=pid would hide.
        ProcSubset = "all";
        ReadWritePaths = [ "/var/lib/inkling-inference" ];

        DeviceAllow = [
          "char-nvidia-uvm rw"
          "char-nvidia rw"
        ];

        # llama-server serves HTTP and needs no capabilities, namespaces, or
        # sockets beyond IP and the local sockets used by the NVIDIA libraries.
        CapabilityBoundingSet = [ "" ];
        RestrictNamespaces = true;
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
          "AF_UNIX"
        ];
        SystemCallArchitectures = "native";
      };
    };
  };
}
