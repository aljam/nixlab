{
  lib,
  pkgs,
  ...
}:

let
  winsur-kde = pkgs.stdenv.mkDerivation rec {
    pname = "winsur-kde";
    version = "unstable-2026-11-29";

    src = pkgs.fetchzip {
      url = "https://github.com/yeyushengfan258/WinSur-kde/archive/refs/heads/master.tar.gz";
      hash = "sha256-DpuseusaVRvoursutUKjERm95rjd9tmZ4rGsjz13WOo=";
    };

    dontBuild = true;

    installPhase = ''
      runHook preInstall

      mkdir -p \
        $out/share/plasma/desktoptheme \
        $out/share/plasma/look-and-feel \
        $out/share/color-schemes \
        $out/share/Kvantum \
        $out/share/aurorae/themes \
        $out/share/sddm/themes

      cp -r plasma/desktoptheme/* $out/share/plasma/desktoptheme/
      cp -r plasma/look-and-feel/com.github.yeyushengfan258.WinSur-dark \
        $out/share/plasma/look-and-feel/
      cp -r color-schemes/*.colors $out/share/color-schemes/
      cp -r Kvantum/* $out/share/Kvantum/
      cp -r aurorae/* $out/share/aurorae/themes/
      cp -r sddm-dark $out/share/sddm/themes/WinSur-dark

      runHook postInstall
    '';

    meta = with lib; {
      description = "WinSur KDE theme collection";
      license = licenses.gpl3Only;
      platforms = platforms.linux;
    };
  };
in
{
  home.packages = with pkgs; [
    winsur-kde
    qt6Packages.qtstyleplugin-kvantum
    papirus-icon-theme
    bibata-cursors
  ];

  programs.plasma.workspace = {
    lookAndFeel = "com.github.yeyushengfan258.WinSur-dark";
    colorScheme = "WinSurDark";
    iconTheme = "Papirus-Dark";
    cursor.theme = "Bibata-Modern-Ice";
  };

  # WinSur Dark is a dark scheme; pin the foreground colors so KDE/Qt apps do
  # not fall back to a dark-on-dark palette when run under Hyprland.
  programs.plasma.configFile.kdeglobals = {
    "Colors:Window".ForegroundNormal = "255,255,255";
    "Colors:View".ForegroundNormal = "255,255,255";
    "Colors:Button".ForegroundNormal = "255,255,255";
    "Colors:Selection".ForegroundNormal = "255,255,255";
  };

  xdg.configFile."Kvantum/kvantum.kvconfig".text = ''
    [General]
    theme=WinSur-dark
  '';

  # No WinSur GTK theme exists, so GTK apps get Adwaita-dark plus the same
  # icons and cursor as the Plasma/Qt side.
  gtk = {
    enable = true;
    theme = {
      name = "Adwaita-dark";
      package = pkgs.gnome-themes-extra;
    };
    iconTheme = {
      name = "Papirus-Dark";
      package = pkgs.papirus-icon-theme;
    };
    cursorTheme = {
      name = "Bibata-Modern-Ice";
      package = pkgs.bibata-cursors;
    };
    gtk3.extraConfig.gtk-application-prefer-dark-theme = 1;
    gtk4.extraConfig.gtk-application-prefer-dark-theme = 1;
  };

  # libadwaita/GTK4 apps follow this key instead of the theme name.
  dconf.settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";
}
