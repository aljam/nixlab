{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.modules.features.emulation.enable = lib.mkEnableOption "emulators and ROM-hacking tools";

  config = lib.mkIf config.modules.features.emulation.enable {
    environment.systemPackages = with pkgs; [
      mgba
      melonds
      mesen
      retroarch-full
      flips
      asar
      imhex
      hexedit
      rgbds
      tiled
      libresprite
      pcsx2
      rpcs3
      ppsspp
      dolphin-emu
      cemu
      armips
      xdelta
      ghidra
      mame-tools
    ];

    # Grants Dolphin raw access to GC controller adapters
    services.udev.packages = [ pkgs.dolphin-emu ];
  };
}
