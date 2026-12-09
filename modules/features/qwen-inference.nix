{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.modules.features.qwenInference;

  # Qwen4 needs llama.cpp b12969 or newer. The nixpkgs package is newer than
  # that, but its CUDA toolchain target list does not include the P40's Pascal
  # compute capability 6.1, so pin the CUDA 12.9 package set and target sm_61.
  llamaCppCuda =
    (pkgs.llama-cpp.override {
      cudaSupport = true;
      cudaPackages = pkgs.cudaPackages_12_9;
    }).overrideAttrs
      (old: {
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

  startScript = pkgs.writeShellScript "qwen-inference-start" ''
    exec ${cfg.package}/bin/llama-server \
      --host ${lib.escapeShellArg cfg.host} \
      --port ${toString cfg.port} \
      --model ${lib.escapeShellArg cfg.modelPath} \
      --alias qwen4-local \
      --ctx-size ${toString cfg.contextLength} \
      --parallel ${toString cfg.parallelSlots} \
      --kv-unified \
      --n-gpu-layers ${toString cfg.gpuLayers} \
      --split-mode layer \
      --tensor-split ${lib.escapeShellArg cfg.tensorSplit} \
      ${lib.escapeShellArgs cacheArgs} \
      --jinja \
      --temp 1.0 \
      --top-p 0.95 \
      --top-k 20 \
      --min-p 0.0 \
      ${
        lib.optionalString (cfg.apiKeyFile != null) "--api-key-file ${lib.escapeShellArg cfg.apiKeyFile}"
      } \
      ${lib.escapeShellArgs cfg.extraArgs}
  '';

  clientRule = ip: ''
    ip saddr ${ip} tcp dport ${toString cfg.port} accept comment "Qwen4 inference client"
  '';
in
{
  options.modules.features.qwenInference = {
    enable = lib.mkEnableOption "Qwen4 local inference server using llama.cpp";

    package = lib.mkOption {
      type = lib.types.package;
      default = llamaCppCuda;
      description = "CUDA-enabled llama.cpp package used to provide llama-server.";
    };

    modelPath = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/qwen-inference/Qwen4-35B-A3B-OBLITERATED-Q4_K_M.gguf";
      description = "Absolute path to the Qwen4 GGUF model file.";
    };

    host = lib.mkOption {
      type = lib.types.str;
      default = "192.168.1.3";
      description = "LAN address for llama-server to listen on.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 8003;
      description = "TCP port for llama-server to listen on.";
    };

    allowedClients = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Source IP addresses allowed to reach the Qwen4 inference API.";
    };

    contextLength = lib.mkOption {
      type = lib.types.int;
      default = 32768;
      description = "Context window size in tokens. The Q4_K_M model leaves roughly 13 GiB free across both P40s for KV cache and compute buffers at this size.";
    };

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

    tensorSplit = lib.mkOption {
      type = lib.types.str;
      default = "1,1";
      description = "Relative VRAM allocation across CUDA devices.";
    };

    apiKeyFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = "/run/secrets/inkling_api_key";
      description = "Path to a file containing the llama-server API key. Reuses the existing local inference key so no new secret has to be encrypted.";
    };

    extraArgs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Additional llama-server arguments.";
    };
  };

  config = lib.mkIf cfg.enable {
    networking.firewall.extraInputRules = lib.concatMapStrings clientRule cfg.allowedClients;

    users.users.qwen-inference = {
      isSystemUser = true;
      group = "qwen-inference";
      extraGroups = [ "video" ];
      description = "Qwen4 llama.cpp inference service";
    };

    users.groups.qwen-inference = { };

    sops.secrets.inkling_api_key = lib.mkIf (cfg.apiKeyFile != null) {
      sopsFile = ../../secrets/common.yaml;
      format = "yaml";
      key = "inkling_api_key";
      path = cfg.apiKeyFile;
      owner = "qwen-inference";
      group = "qwen-inference";
      restartUnits = [ "qwen-inference.service" ];
    };

    roles.security.systemdHardenedServices = [ "qwen-inference" ];

    systemd.services.qwen-inference = {
      description = "Qwen4 local inference server";
      wantedBy = [ "multi-user.target" ];
      after = [ "network.target" ];
      conflicts = [ "inkling-inference.service" ];

      serviceConfig = {
        Type = "simple";
        User = "qwen-inference";
        Group = "qwen-inference";
        StateDirectory = "qwen-inference";

        ExecStartPre = [
          "${pkgs.coreutils}/bin/test -f ${lib.escapeShellArg cfg.modelPath}"
        ];

        ExecStart = "${startScript}";

        Restart = "on-failure";
        RestartSec = "5s";
        TimeoutStartSec = "15min";

        # CUDA needs the host NVIDIA devices; the shared baseline handles the
        # rest of the filesystem and kernel sandboxing.
        PrivateDevices = false;
        ProcSubset = "all";
        ReadWritePaths = [ "/var/lib/qwen-inference" ];

        DeviceAllow = [
          "char-nvidia-uvm rw"
          "char-nvidia rw"
        ];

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
