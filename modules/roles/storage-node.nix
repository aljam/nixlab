{ inputs, ... }:

{
  imports = [
    inputs.disko.nixosModules.disko
    ../features/sanoid.nix
    ../features/zfs-base.nix
  ];

  modules.features.zfs-base.enable = true;
  modules.features.sanoid.enable = true;
}
