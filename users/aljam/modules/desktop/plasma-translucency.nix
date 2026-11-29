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

  qdbus = "${pkgs.kdePackages.qttools}/bin/qdbus";

  colorizerAlphaScript = pkgs.writeShellScript "set-colorizer-alpha" ''
    set -euo pipefail

    # Discover the colorizer D-Bus service name dynamically
    SERVICE=$(${qdbus} | grep -o 'luisbocanegra.panel.colorizer.c[0-9]*.w[0-9]*' | head -n1)
    if [ -z "$SERVICE" ]; then
      echo "Colorizer D-Bus service not found" >&2
      exit 1
    fi

    echo "Using colorizer service: $SERVICE"

    # Set alpha=0.7 on all panel states
    for state in normal hovered expanded needsAttention busy; do
      ${qdbus} "$SERVICE" /preset "$SERVICE.property" \
        "panel.''${state}.backgroundColor.alpha 0.7"
      ${qdbus} "$SERVICE" /preset "$SERVICE.property" \
        "panel.''${state}.backgroundColor.custom #000000"
      ${qdbus} "$SERVICE" /preset "$SERVICE.property" \
        "panel.''${state}.backgroundColor.enabled true"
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
      ExecStart = "${pkgs.bash}/bin/bash ${colorizerAlphaScript}";
      Environment = [
        "PATH=${lib.makeBinPath [ pkgs.coreutils pkgs.gnugrep ]}"
      ];
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };
}
