{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.modules.features.diskUtilities.enable =
    lib.mkEnableOption "disk usage inspection utilities";

  config = lib.mkIf config.modules.features.diskUtilities.enable {
    environment.systemPackages = with pkgs; [
      duf
      dust
    ];
  };
}
