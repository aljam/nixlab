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
    ../../users/pervitiner/nixos.nix
  ];

  networking.hostId = "acccc16e"; # Required for ZFS

  home-manager.users.pervitiner = import ../../users/pervitiner/home.nix;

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

  modules.features.inklingInference = {
    enable = true;
    allowedClients = [ "192.168.1.1" ];
  };
}
