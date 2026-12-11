{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.modules.features.talon;

  # nisfeb/talon (the Urbit chat client) ships only as an AppImage on Linux.
  # Pin the release asset and wrap it so it lands on PATH and in the desktop
  # launcher like any other package. Bump `version` and `hash` together on
  # upgrade; the hash is the SRI form of the asset's sha256.
  talon = pkgs.appimageTools.wrapType2 {
    pname = "talon";
    version = "1.8.58";

    src = pkgs.fetchurl {
      url = "https://github.com/nisfeb/talon/releases/download/v1.8.58/Talon-x86_64.AppImage";
      hash = "sha256-xeaIP3/gslmN6BaRboAQVkJBUIKV85UrSNz1Yzi9hio=";
    };

    # Compose Desktop / Skia runtime deps the AppImage expects on the host.
    extraPkgs =
      pkgs: with pkgs; [
        libGL
        libxkbcommon
        fontconfig
        freetype
      ];

    extraInstallCommands = ''
      install -Dm444 ${desktopItem}/share/applications/*.desktop -t $out/share/applications/
    '';
  };

  desktopItem = pkgs.makeDesktopItem {
    name = "talon";
    desktopName = "Talon";
    comment = "Native Urbit chat client";
    exec = "talon";
    categories = [
      "Network"
      "Chat"
    ];
  };
in
{
  options.modules.features.talon.enable = lib.mkEnableOption "Talon, the nisfeb Urbit chat client";

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ talon ];
  };
}
