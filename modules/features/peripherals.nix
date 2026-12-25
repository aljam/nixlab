{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.modules.features.peripherals.enable =
    lib.mkEnableOption "desktop peripheral management tools";

  config = lib.mkIf config.modules.features.peripherals.enable {
    # Installs qFlipper and the upstream Flipper Zero udev rules so a
    # logged-in desktop user can reach the device without root.
    hardware.flipperzero.enable = true;

    environment.systemPackages = with pkgs; [
      solaar
    ];
  };
}
