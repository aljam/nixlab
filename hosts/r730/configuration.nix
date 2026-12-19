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

  # Qwen4 and Inkling each need both P40s, so only one can run at a time.
  # Inkling stays configured for rollback: disable Qwen4 and re-enable it to
  # switch back without editing a module.
  modules.features.inklingInference = {
    enable = false;
    allowedClients = [ config.networking.fleet.proxy.ip ];
  };

  # NemoChonk also needs both P40s. To try it, disable qwenInference, enable
  # this, and put the GGUF shards in /var/lib/nemochonk-inference. 16K context
  # leaves room for the experts that stay in RAM.
  modules.features.nemochonkInference = {
    enable = false;
    contextLength = 16384;
    allowedClients = [ config.networking.fleet.proxy.ip ];
  };

  # Rollback of a bad nightly upgrade (modules/features/upgrade-rollback.nix).
  # Setting criticalUnits replaces the derived list, so sshd and upsmon are
  # repeated here. qwen-inference is the inference server this host exists
  # for, and gpu-fan-control keeps the P40s cool while it runs. inkling is
  # disabled. A model load keeps the unit active, so the default settle and
  # timeout are enough.
  modules.features.upgrade-rollback = {
    enable = true;
    criticalUnits = [
      "sshd.service"
      "upsmon.service"
      "qwen-inference.service"
      "gpu-fan-control.service"
    ];
  };

  modules.features.qwenInference = {
    enable = false;
    allowedClients = [ config.networking.fleet.proxy.ip ];
  };
}
