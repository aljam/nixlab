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
      normal = {
        enabled = true;
        blurBehind = false;
        flattenOnDeFloat = false;
        backgroundClipping = false;
        backgroundColor = {
          enabled = true;
          lightnessValue = 0.5;
          saturationValue = 0.5;
          alpha = 0.35;
          systemColor = "backgroundColor";
          systemColorSet = "View";
          custom = "#000000";
          list = [];
          followColor = 0;
          saturationEnabled = false;
          lightnessEnabled = false;
          animation = { enabled = false; interval = 3000; smoothing = 800; };
          sourceType = 1;
          gradient = {
            stops = [
              { color = "#ff0000"; position = 0; }
              { color = "#f9f54e"; position = 0.25; }
              { color = "#21fd00"; position = 0.5; }
              { color = "#0e1eff"; position = 0.75; }
              { color = "#fd12ff"; position = 1; }
            ];
            orientation = 0;
          };
          image = { source = ""; fillMode = 2; };
        };
        foregroundColor = {
          enabled = false;
          lightnessValue = 0.5;
          saturationValue = 0.5;
          alpha = 1;
          systemColor = "highlightColor";
          systemColorSet = "View";
          custom = "#fc0000";
          list = [];
          followColor = 0;
          saturationEnabled = false;
          lightnessEnabled = false;
          animation = { enabled = false; interval = 3000; smoothing = 800; };
          sourceType = 1;
        };
        radius = {
          enabled = false;
          corner = { topLeft = 5; topRight = 5; bottomRight = 5; bottomLeft = 5; };
        };
        margin = {
          enabled = false;
          side = { right = 0; left = 0; top = 0; bottom = 0; };
        };
        padding = {
          enabled = false;
          side = { right = 0; left = 0; top = 0; bottom = 0; };
        };
        border = {
          enabled = false;
          customSides = false;
          custom = {
            widths = { left = 0; bottom = 3; right = 0; top = 0; };
            margin = { enabled = false; side = { right = 0; left = 0; top = 0; bottom = 0; }; };
            radius = { enabled = false; corner = { topLeft = 5; topRight = 5; bottomRight = 5; bottomLeft = 5; }; };
          };
          width = 0;
          color = {
            lightnessValue = 0.5;
            saturationValue = 0.5;
            alpha = 1;
            systemColor = "highlightColor";
            systemColorSet = "View";
            custom = "#ff6c06";
            list = [];
            followColor = 0;
            saturationEnabled = false;
            lightnessEnabled = false;
            animation = { enabled = false; interval = 3000; smoothing = 800; };
            sourceType = 1;
            enabled = true;
          };
        };
        borderSecondary = {
          enabled = false;
          customSides = false;
          custom = {
            widths = { left = 0; bottom = 3; right = 0; top = 0; };
            margin = { enabled = false; side = { right = 0; left = 0; top = 0; bottom = 0; }; };
            radius = { enabled = false; corner = { topLeft = 5; topRight = 5; bottomRight = 5; bottomLeft = 5; }; };
          };
          width = 0;
          color = {
            lightnessValue = 0.5;
            saturationValue = 0.5;
            alpha = 1;
            systemColor = "highlightColor";
            systemColorSet = "View";
            custom = "#ff6c06";
            list = [];
            followColor = 0;
            saturationEnabled = false;
            lightnessEnabled = false;
            animation = { enabled = false; interval = 3000; smoothing = 800; };
            sourceType = 1;
            enabled = true;
          };
        };
        shadow = {
          background = {
            enabled = false;
            color = {
              lightnessValue = 0.5;
              saturationValue = 0.5;
              alpha = 1;
              systemColor = "backgroundColor";
              systemColorSet = "View";
              custom = "#000000";
              list = [];
              followColor = 0;
              saturationEnabled = false;
              lightnessEnabled = false;
              animation = { enabled = false; interval = 3000; smoothing = 800; };
              sourceType = 1;
              enabled = true;
            };
            size = 5;
            xOffset = 0;
            yOffset = 0;
          };
          foreground = {
            enabled = false;
            color = {
              lightnessValue = 0.5;
              saturationValue = 0.5;
              alpha = 1;
              systemColor = "backgroundColor";
              systemColorSet = "View";
              custom = "#000000";
              list = [];
              followColor = 0;
              saturationEnabled = false;
              lightnessEnabled = false;
              animation = { enabled = false; interval = 3000; smoothing = 800; };
              sourceType = 1;
              enabled = true;
            };
            size = 5;
            xOffset = 0;
            yOffset = 0;
          };
        };
      };
      busy = { enabled = false; };
      hovered = { enabled = false; };
      needsAttention = { enabled = false; };
      expanded = { enabled = false; };
    };
    widgets = { normal = { enabled = false; }; };
    trayWidgets = { normal = { enabled = false; }; };
    nativePanel = {
      background = { enabled = true; opacity = 1; shadow = true; };
      floatingDialogs = false;
      floatingDialogsAllowOverride = false;
      fillAreaOnDeFloat = true;
      hideWhenNoWidgetsAreVisible = false;
    };
    stockPanelSettings = {
      screen = { enabled = false; value = 0; };
      position = { enabled = false; value = "top"; };
      alignment = { enabled = false; value = "center"; };
      lengthMode = { enabled = false; value = "fill"; };
      visibility = { enabled = false; value = "none"; };
      opacity = { enabled = false; value = "adaptive"; };
      floating = { enabled = false; value = false; };
      thickness = { enabled = false; value = 48; };
      visible = { enabled = false; value = true; };
    };
    configurationOverrides = { overrides = {}; associations = []; };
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
