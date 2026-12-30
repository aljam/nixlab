{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.modules.features.audio.enable = lib.mkEnableOption "PipeWire desktop audio";

  config = lib.mkIf config.modules.features.audio.enable {
    security.rtkit.enable = true;

    services.pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true; # Required for 32-bit audio in Fightcade/Wine
      pulse.enable = true;
    };

    environment.systemPackages = with pkgs; [
      easyeffects
    ];
  };
}
