{
  lib,
  pkgs,
  ...
}:

let
  winsur-kde = pkgs.fetchzip {
    name = "winsur-kde";
    url = "https://github.com/yeyushengfan258/WinSur-kde/archive/refs/heads/master.tar.gz";
    sha256 = "1sjqfwyqzb5iwacxkxnxp3kbs68ild1babmvpbl1nm8sxdxar6qf";
  };

  winsur-dark-plasma-theme = pkgs.runCommand "winsur-dark-plasma-theme" { } ''
    mkdir -p $out/share/plasma/desktoptheme
    cp -r ${winsur-kde}/plasma/desktoptheme/WinSur-dark \
      $out/share/plasma/desktoptheme/WinSur-dark
  '';

  colorizerGlobalSettings = builtins.toJSON {
    panel = {
      enabled = true;
      blurBehind = false;
      backgroundColor = {
        enabled = true;
        alpha = 0.35;
        custom = "#000000";
        sourceType = 1;
        lightnessValue = 0.5;
        saturationValue = 0.5;
        systemColor = "backgroundColor";
        systemColorSet = "View";
        list = [];
        followColor = 0;
        saturationEnabled = false;
        lightnessEnabled = false;
        animation = {
          enabled = false;
          interval = 3000;
          smoothing = 800;
        };
      };
    };
  };
in
{
  home.packages = [
    winsur-dark-plasma-theme
    pkgs.plasma-panel-colorizer
  ];

  programs.plasma.workspace.theme = "WinSur-dark";

  programs.plasma.panels = [
    {
      location = "bottom";
      height = 44;
      opacity = "translucent";
      floating = true;
      screen = "all";
      widgets = [
        {
          name = "luisbocanegra.panel.colorizer";
        }
      ];
    }
  ];

  programs.plasma.configFile = {
    "plasma-org.kde.plasma.desktop-appletsrc" = {
      "Containments/3/Applets/99" = {
        plugin = "luisbocanegra.panel.colorizer";
        immutability = 1;
      };
      "Containments/3/Applets/99/Configuration/General" = {
        isEnabled = true;
        globalSettings = colorizerGlobalSettings;
      };
    };

    "kwinrc"."Plugins/blurEnabled".value = true;
    "kwinrc"."Effect-blur/BlurStrength".value = 8;
    "kwinrc"."Effect-blur/NoiseStrength".value = 3;
  };

  programs.plasma.window-rules = [
    {
      description = "Terminal translucency";
      match = {
        window-class = {
          value = "(kitty|alacritty|foot|wezterm|konsole)";
          type = "regex";
        };
      };

      apply = {
        opacityactive = {
          value = 0.90;
          apply = "force";
        };
        opacityinactive = {
          value = 0.80;
          apply = "force";
        };
      };
    }
  ];
}
