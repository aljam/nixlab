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

  colorizerAlphaScript = pkgs.writeShellScript "set-colorizer-alpha" ''
    #!/usr/bin/env bash
    # Wait for plasmashell to be ready
    for i in {1..30}; do
      if qdbus luisbocanegra.panel.colorizer.all.property >/dev/null 2>&1; then
        break
      fi
      sleep 1
    done

    # Set alpha=0.7 on all panel states
    for state in normal hovered expanded needsAttention busy; do
      qdbus luisbocanegra.panel.colorizer.all.property \
        "panel.''${state}.backgroundColor.alpha" '{"enabled": true, "value": 0.7}'
      qdbus luisbocanegra.panel.colorizer.all.property \
        "panel.''${state}.backgroundColor.custom" '{"enabled": true, "value": "#000000"}'
      qdbus luisbocanegra.panel.colorizer.all.property \
        "panel.''${state}.backgroundColor.enabled" '{"enabled": true, "value": true}'
    done
  '';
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
  };

  systemd.user.services.set-colorizer-alpha = {
    Unit = {
      Description = "Set colorizer panel alpha via D-Bus";
      After = [ "plasma-plasmashell.service" ];
      Wants = [ "plasma-plasmashell.service" ];
    };

    Service = {
      Type = "oneshot";
      ExecStart = "${colorizerAlphaScript}";
      Environment = [ "PATH=${lib.makeBinPath [ pkgs.kdePackages.qttools ]}" ];
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };
}
