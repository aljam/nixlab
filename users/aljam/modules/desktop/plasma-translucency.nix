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

  colorAnimation = {
    enabled = false;
    interval = 3000;
    smoothing = 800;
  };

  colorGradient = {
    orientation = 0;
    stops = [
      { color = "#ff0000"; position = 0; }
      { color = "#f9f54e"; position = 0.25; }
      { color = "#21fd00"; position = 0.5; }
      { color = "#0e1eff"; position = 0.75; }
      { color = "#fd12ff"; position = 1; }
    ];
  };

  colorList = [
    "#ED8796" "#A6DA95" "#EED49F" "#8AADF4" "#F5BDE6" "#8BD5CA" "#f5a97f"
  ];

  mkColor = alpha: custom: enabled: sourceType: systemColor: {
    alpha = alpha;
    animation = colorAnimation;
    custom = custom;
    enabled = enabled;
    followColor = 0;
    gradient = colorGradient;
    image = { fillMode = 2; source = ""; };
    lightnessEnabled = false;
    lightnessValue = 0.5;
    list = colorList;
    saturationEnabled = false;
    saturationValue = 0.5;
    sourceType = sourceType;
    systemColor = systemColor;
    systemColorSet = "View";
  };

  mkBorder = {
    color = mkColor 1 "#ff6c06" true 1 "highlightColor";
    custom = {
      margin = { enabled = false; side = { bottom = 0; left = 0; right = 0; top = 0; }; };
      radius = { corner = { bottomLeft = 5; bottomRight = 5; topLeft = 5; topRight = 5; }; enabled = false; };
      widths = { bottom = 3; left = 0; right = 0; top = 0; };
    };
    customSides = false;
    enabled = false;
    width = 0;
  };

  mkShadow = {
    background = {
      color = mkColor 1 "#000000" true 1 "backgroundColor";
      enabled = false;
      size = 5;
      xOffset = 0;
      yOffset = 0;
    };
    foreground = {
      color = mkColor 1 "#000000" true 1 "backgroundColor";
      enabled = false;
      size = 5;
      xOffset = 0;
      yOffset = 0;
    };
  };

  mkState = bgColor: {
    backgroundClipping = false;
    backgroundColor = bgColor;
    blurBehind = false;
    border = mkBorder;
    borderSecondary = mkBorder;
    enabled = false;
    flattenOnDeFloat = false;
    foregroundColor = mkColor 1 "#fc0000" false 1 "highlightColor";
    margin = { enabled = false; side = { bottom = 0; left = 0; right = 0; top = 0; }; };
    padding = { enabled = false; side = { bottom = 0; left = 0; right = 0; top = 0; }; };
    radius = { corner = { bottomLeft = 5; bottomRight = 5; topLeft = 5; topRight = 5; }; enabled = false; };
    shadow = mkShadow;
  };

  translucentBg = mkColor 0.7 "#000000" true 1 "backgroundColor";
  defaultBg = mkColor 1 "#013eff" false 1 "backgroundColor";

  colorizerGlobalSettings = builtins.toJSON {
    configurationOverrides = { associations = []; overrides = {}; };
    nativePanel = {
      background = { enabled = true; opacity = 0; shadow = true; };
      fillAreaOnDeFloat = true;
      floatingDialogs = false;
      floatingDialogsAllowOverride = false;
      hideWhenNoWidgetsAreVisible = false;
    };
    panel = {
      busy = mkState defaultBg;
      expanded = mkState defaultBg;
      hovered = mkState defaultBg;
      needsAttention = mkState defaultBg;
      normal = (mkState translucentBg) // { enabled = true; };
      enabled = true;
      flattenOnDeFloat = false;
      margin = { enabled = false; side = { bottom = 0; left = 0; right = 0; top = 0; }; };
      padding = { enabled = false; side = { bottom = 0; left = 0; right = 0; top = 0; }; };
      radius = { corner = { bottomLeft = 5; bottomRight = 5; topLeft = 5; topRight = 5; }; enabled = false; };
      shadow = mkShadow;
    };
    stockPanelSettings = {
      alignment = { enabled = false; value = "center"; };
      floating = { enabled = false; value = false; };
      lengthMode = { enabled = false; value = "fill"; };
      opacity = { enabled = true; value = "translucent"; };
      position = { enabled = false; value = "top"; };
      screen = { enabled = false; value = 0; };
      thickness = { enabled = false; value = 48; };
      visibility = { enabled = false; value = "none"; };
      visible = { enabled = false; value = true; };
    };
    trayWidgets = {
      busy = mkState defaultBg;
      expanded = mkState defaultBg;
      hovered = mkState defaultBg;
      needsAttention = mkState defaultBg;
      normal = mkState defaultBg;
      customCellSize = 22;
      customCellSizeEnabled = false;
      wideTrayArrow = false;
    };
    widgets = {
      busy = mkState defaultBg;
      expanded = mkState defaultBg;
      hovered = mkState defaultBg;
      needsAttention = mkState defaultBg;
      normal = mkState defaultBg;
      fontConfig = {
        enabled = false;
        font = {
          family = "";
          familyOverride = false;
          italic = true;
          italicOverride = false;
          pointSize = 10;
          pointSizeOverride = false;
          underline = true;
          underlineOverride = false;
          weight = 400;
          weightOverride = false;
        };
      };
      margin = { enabled = false; side = { bottom = 0; left = 0; right = 0; top = 0; }; };
      opacity = 1;
      radius = { corner = { bottomLeft = 5; bottomRight = 5; topLeft = 5; topRight = 5; }; enabled = false; };
      shadow = mkShadow;
      spacing = 4;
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

    "plasma-org.kde.plasma.desktop-appletsrc"."Containments/3/Applets/99/Configuration/General".globalSettings.value = colorizerGlobalSettings;
  };
}
