{
  config,
  lib,
  ...
}:
let
  cfg = config.modules.features.zfs-base;
in
{
  options.modules.features.zfs-base.enable = lib.mkEnableOption "ZFS scrub and root-import defaults";

  config = lib.mkIf cfg.enable {
    boot.zfs.forceImportRoot = false;

    services.zfs.autoScrub = {
      enable = true;
      interval = "Sun, 02:00";
    };
  };
}
