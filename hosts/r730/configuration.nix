{
  config,
  pkgs,
  ...
}:

{
  imports = [
    ./hardware-configuration.nix
    ./disko-config.nix
    ../../modules/hardware/dell-poweredge.nix
    ../../modules/roles/server-core.nix
    ../../modules/roles/storage-node.nix
    ../../modules/features/nvidia-headless.nix
    ../../modules/features/disk-health.nix
    ../../modules/features/huggingface-cli.nix
    ../../modules/features/gpu-fan-control.nix
    ../../modules/features/inkling-inference.nix
    ../../modules/features/nemochonk-inference.nix
    ../../modules/features/qwen-inference.nix
    ../../modules/features/ups.nix
  ];

  # Shuts down when the UPS on r820 signals a forced shutdown.
  modules.features.ups = {
    enable = true;
    role = "secondary";
  };

  networking.hostId = "acccc16e"; # Required for ZFS

  modules.features.sanoid = {
    enable = true;

    datasets = {
      "r730pool/root" = {
        useTemplate = [ "storage" ];
        recursive = true;
      };
      "r730pool/nix" = {
        useTemplate = [ "storage" ];
        recursive = true;
      };
      "r730pool/home" = {
        useTemplate = [ "storage" ];
        recursive = true;
      };
    };
  };

  modules.features.disk-health = {
    enable = true;
    autoDiscover = true;
  };

  modules.features.huggingfaceCli.enable = true;

  modules.features.gpuFanControl.enable = true;

  # Qwen4, Inkling and NemoChonk each need both P40s, so only one can run at
  # a time. Inkling and Qwen4 stay configured for rollback: disable
  # NemoChonk and re-enable one of them to switch back without editing a
  # module.
  modules.features.inklingInference = {
    enable = false;
    allowedClients = [ config.networking.fleet.proxy.ip ];
  };

  # GGUF shards live in /var/lib/nemochonk-inference. At 64K context with a
  # 53,47 split GPU 0 had about 3.1 GiB free and GPU 1 about 0.26 GiB
  # (nvidia-smi). 56,44 moves more layers to GPU 0 to make room for the
  # 128K KV cache. If it runs out of VRAM, go back to 65536 with "53,47"
  # or try 98304.
  # One slot: with two, a 112K prompt and a 20K prompt ran together, summed
  # past the shared 131072-token pool and llama-server aborted both with
  # "Context size has been exceeded". A second request now waits in the queue.
  modules.features.nemochonkInference = {
    enable = true;
    contextLength = 131072;
    parallelSlots = 1;
    tensorSplit = "56,44";
    allowedClients = [ config.networking.fleet.proxy.ip ];
  };

  # Rollback of a bad nightly upgrade (modules/features/upgrade-rollback.nix).
  # Setting criticalUnits replaces the derived list, so sshd and upsmon are
  # repeated here. nemochonk-inference is the inference server this host
  # exists for, and gpu-fan-control keeps the P40s cool while it runs. qwen
  # and inkling are disabled. A model load keeps the unit active, so the
  # default settle and timeout are enough.
  modules.features.upgrade-rollback = {
    enable = true;
    criticalUnits = [
      "sshd.service"
      "upsmon.service"
      "nemochonk-inference.service"
      "gpu-fan-control.service"
    ];
  };

  modules.features.qwenInference = {
    enable = false;
    allowedClients = [ config.networking.fleet.proxy.ip ];
  };
}
