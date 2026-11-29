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
      hash = "sha256-+u8ZHiqUlNrmzOcUijnK575FhPFGulIfcA6ZmyTxFhg=";
    };

    dontBuild = true;

    installPhase = ''
      runHook preInstall

      mkdir -p \
        $out/share/plasma/desktopthemes \
        $out/share/color-schemes \
        $out/share/Kvantum \
        $out/share/aurorae/themes \
        $out/share/sddm/themes

      cp -r plasma/desktoptheme/* $out/share/plasma/desktopthemes/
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
    kdePackages.kvantum
    papirus-icon-theme
    bibata-cursors
  ];

  programs.plasma.workspace = {
    theme = "WinSur-dark";
    colorScheme = "WinSur-dark";
    iconTheme = "Papirus-Dark";
    cursor.theme = "Bibata-Modern-Ice";
  };

  xdg.configFile."Kvantum/kvantum.kvconfig".text = ''
    [General]
    theme=WinSur-dark
  '';
}
