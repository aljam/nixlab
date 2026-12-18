# Shared llama-server service for r730's two Tesla P40s. qwen-inference.nix and
# inkling-inference.nix each call this with what differs (model, port, package,
# extra flags) and get their own modules.features.<name>Inference options and
# <name>-inference.service. Only one of them can run at a time: both need
# both GPUs.
#
#   name, label   option and unit prefix ("qwen" -> qwenInference,
#                 qwen-inference.service) and the name used in descriptions
#   package       module args -> CUDA llama.cpp package (the option default)
#   modelFile     GGUF file name under /var/lib/<name>-inference
#   port          default TCP port
#   tensorSplit   default --tensor-split
#   conflicts     units that must not run together with this one
#   extraOptions  lib -> extra options for this model only
#   afterModel,   { cfg, lib } -> extra llama-server flags, one string per
#   beforeCache,  line, placed after --model, before the KV-cache flags and
#   afterCache    after them
{
  name,
  label,
  package,
  modelFile,
  port,
  tensorSplit,
  conflicts ? [ ],
  extraOptions ? _: { },
  afterModel ? _: [ ],
  beforeCache ? _: [ ],
  afterCache ? _: [ ],
}:

{
  config,
  lib,
  pkgs,
  ...
}@args:

let
  cfg = config.modules.features."${name}Inference";
  unit = "${name}-inference";

  cacheArgs =
    lib.optionals (cfg.cacheTypeK != "f16") [
      "--cache-type-k"
      cfg.cacheTypeK
    ]
    ++ lib.optionals (cfg.cacheTypeV != "f16") [
      "--cache-type-v"
      cfg.cacheTypeV
    ];

  # One flag per line, each line ending in a backslash except the last.
  startScript = pkgs.writeShellScript "${unit}-start" (
    "exec ${cfg.package}/bin/llama-server \\\n"
    + lib.concatMapStrings (line: "  ${line} \\\n") (
      [
        "--host ${lib.escapeShellArg cfg.host}"
        "--port ${toString cfg.port}"
        "--model ${lib.escapeShellArg cfg.modelPath}"
      ]
      ++ afterModel { inherit cfg lib; }
      ++ [
        "--ctx-size ${toString cfg.contextLength}"
        "--parallel ${toString cfg.parallelSlots}"
        "--kv-unified"
        "--n-gpu-layers ${toString cfg.gpuLayers}"
        "--split-mode layer"
        "--tensor-split ${lib.escapeShellArg cfg.tensorSplit}"
      ]
      ++ beforeCache { inherit cfg lib; }
      ++ [ (lib.escapeShellArgs cacheArgs) ]
      ++ afterCache { inherit cfg lib; }
      ++ [
        (lib.optionalString (cfg.apiKeyFile != null) "--api-key-file ${lib.escapeShellArg cfg.apiKeyFile}")
      ]
    )
    + "  ${lib.escapeShellArgs cfg.extraArgs}\n"
  );

  clientRule = ip: ''
    ip saddr ${ip} tcp dport ${toString cfg.port} accept comment "${label} inference client"
  '';
in
{
  options.modules.features."${name}Inference" = {
    enable = lib.mkEnableOption "${label} local inference server using llama.cpp";

    package = lib.mkOption {
      type = lib.types.package;
      default = package args;
      description = "CUDA-enabled llama.cpp package used to provide llama-server.";
    };

    modelPath = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/${unit}/${modelFile}";
      description = "Absolute path to the ${label} GGUF model file.";
    };

    host = lib.mkOption {
      type = lib.types.str;
      default = config.networking.fleet.r730.ip;
      description = "LAN address for llama-server to listen on.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = port;
      description = "TCP port for llama-server to listen on.";
    };

    allowedClients = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Source IP addresses allowed to reach the ${label} inference API.";
    };

    # 128K context. Measured on the dual P40s after the 96K step (docs/code-reviews/
    # 2026-12-04-inkling-context-96k.md): 15.0 GiB and 18.7 GiB, and each extra
    # 1,000 tokens added about 0.10 GiB to GPU 0 and 0.11 GiB to GPU 1. Extending
    # that line to 131072 tokens gives about 18.3 GiB and 22.2 GiB, leaving about
    # 1.8 GiB free on GPU 1 (docs/code-reviews/2026-12-04-inkling-context-128k.md).
    # Lower it to 98304 if the unit fails to start with a CUDA out-of-memory error.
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

    tensorSplit = lib.mkOption {
      type = lib.types.str;
      default = tensorSplit;
      description = "Relative VRAM allocation across CUDA devices.";
    };

    apiKeyFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = "/run/secrets/llama_api_key";
      description = "Path to a file containing the llama-server API key. llama.cpp reads the key directly from this file.";
    };

    extraArgs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Additional llama-server arguments.";
    };
  }
  // extraOptions lib;

  config = lib.mkIf cfg.enable {
    networking.firewall.extraInputRules = lib.concatMapStrings clientRule cfg.allowedClients;

    users.users.${unit} = {
      isSystemUser = true;
      group = unit;
      extraGroups = [ "video" ];
      description = "${label} llama.cpp inference service";
    };

    users.groups.${unit} = { };

    # The encrypted entry in common.yaml is still named inkling_api_key.
    sops.secrets.llama_api_key = lib.mkIf (cfg.apiKeyFile != null) {
      sopsFile = ../../secrets/common.yaml;
      format = "yaml";
      key = "inkling_api_key";
      path = cfg.apiKeyFile;
      owner = unit;
      group = unit;
      restartUnits = [ "${unit}.service" ];
    };

    roles.security.systemdHardenedServices = [ unit ];

    systemd.services.${unit} = {
      description = "${label} local inference server";
      wantedBy = [ "multi-user.target" ];
      after = [ "network.target" ];
      inherit conflicts;

      serviceConfig = {
        Type = "simple";
        User = unit;
        Group = unit;
        StateDirectory = unit;

        ExecStartPre = [
          "${pkgs.coreutils}/bin/test -f ${lib.escapeShellArg cfg.modelPath}"
        ];

        ExecStart = "${startScript}";

        Restart = "on-failure";
        RestartSec = "5s";
        TimeoutStartSec = "15min";

        # The shared baseline (`roles.security.systemdHardenedServices`, set
        # above) supplies NoNewPrivileges, PrivateTmp, ProtectSystem=strict,
        # ProtectHome, ProtectKernel*, ProtectControlGroups, ProtectClock,
        # ProtectHostname, ProtectProc, RestrictSUIDSGID, RestrictRealtime,
        # LockPersonality, and UMask=0077. Only the GPU exceptions and
        # llama-server specific limits are declared here.

        # The CUDA driver needs the host's NVIDIA device nodes.
        PrivateDevices = false;
        # llama.cpp's NVML support reads /proc/driver/nvidia, which the
        # baseline's ProcSubset=pid would hide.
        ProcSubset = "all";
        ReadWritePaths = [ "/var/lib/${unit}" ];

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
