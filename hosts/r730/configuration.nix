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
    allowedClients = [ "192.168.1.1" ];
  };

  modules.features.qwenInference = {
    enable = true;
    allowedClients = [ "192.168.1.1" ];
  };
}
