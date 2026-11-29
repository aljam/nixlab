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

  colorizerBase = {
    globalSettings = {
      stockPanelSettings = {
        opacity = {
          enabled = true;
          value = "translucent";
        };
      };
    };
  };

  translucentPreset = pkgs.writeText "translucent-settings.json" (builtins.toJSON (colorizerBase // {
    normal = { backgroundColor = { alpha = 0.7; custom = "#000000"; enabled = true; }; };
    hovered = { backgroundColor = { alpha = 0.7; custom = "#000000"; enabled = true; }; };
    expanded = { backgroundColor = { alpha = 0.7; custom = "#000000"; enabled = true; }; };
    needsAttention = { backgroundColor = { alpha = 0.7; custom = "#000000"; enabled = true; }; };
    busy = { backgroundColor = { alpha = 0.7; custom = "#000000"; enabled = true; }; };
  }));

  opaquePreset = pkgs.writeText "opaque-settings.json" (builtins.toJSON (colorizerBase // {
    normal = { backgroundColor = { alpha = 1.0; custom = "#000000"; enabled = true; }; };
    hovered = { backgroundColor = { alpha = 1.0; custom = "#000000"; enabled = true; }; };
    expanded = { backgroundColor = { alpha = 1.0; custom = "#000000"; enabled = true; }; };
    needsAttention = { backgroundColor = { alpha = 1.0; custom = "#000000"; enabled = true; }; };
    busy = { backgroundColor = { alpha = 1.0; custom = "#000000"; enabled = true; }; };
  }));

in
{
  home.packages = [
    winsur-dark-plasma-theme
    pkgs.plasma-panel-colorizer
  ];

  home.file = {
    ".config/panel-colorizer/presets/translucent/settings.json".source = "${translucentPreset}";
    ".config/panel-colorizer/presets/opaque/settings.json".source = "${opaquePreset}";
  };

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

  programs.plasma.configFile = {
    "kwinrc"."Plugins/blurEnabled".value = true;
    "kwinrc"."Effect-blur/BlurStrength".value = 8;
    "kwinrc"."Effect-blur/NoiseStrength".value = 3;
  };
}
