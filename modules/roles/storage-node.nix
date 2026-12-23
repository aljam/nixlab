{
  config,
  lib,
  pkgs,
  ...
}:

{
  imports = [
    ../features/sanoid.nix
    ../features/zfs-base.nix
  ];

  modules.features.zfs-base.enable = true;
}
