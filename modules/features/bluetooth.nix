{
  config,
  lib,
  ...
}:

{
  options.modules.features.bluetooth.enable = lib.mkEnableOption "Bluetooth";

  config = lib.mkIf config.modules.features.bluetooth.enable {
    hardware.bluetooth = {
      enable = true;
      powerOnBoot = true;
    };
  };
}
