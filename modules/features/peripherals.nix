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
    environment.systemPackages = with pkgs; [
      solaar
    ];
  };
}
