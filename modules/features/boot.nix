{
  config,
  lib,
  ...
}:

{
  options.modules.features.boot.enable = lib.mkEnableOption "GRUB EFI bootloader defaults";

  config = lib.mkIf config.modules.features.boot.enable {
    boot.loader.systemd-boot.enable = false;
    boot.loader.efi.canTouchEfiVariables = true;
    boot.loader.grub.enable = true;
    boot.loader.grub.efiSupport = true;
    boot.loader.grub.device = "nodev";
    boot.loader.grub.configurationLimit = 10;
  };
}
