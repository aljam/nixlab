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

    devices = [
      { path = "/dev/disk/by-id/wwn-0x5000c5007dd3fee3"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007dd70cb7"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007de11ecb"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f119817"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f1268cb"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f138ae3"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5008f0364e3"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5008f0517e3"; }
    ];
  };

  modules.features.huggingfaceCli.enable = true;

  modules.features.gpuFanControl.enable = true;

  modules.features.inklingInference = {
    enable = true;
    allowedClients = [ "192.168.1.1" ];
  };
}
