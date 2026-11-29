{
  pkgs,
  ...
}:

{
  home.packages = with pkgs; [
    adw-gtk3
    inter
    jetbrains-mono
  ];

  gtk = {
    enable = true;

    theme = {
      name = "adw-gtk3-dark";
      package = pkgs.adw-gtk3;
    };

    iconTheme = {
      name = "Papirus-Dark";
      package = pkgs.papirus-icon-theme;
    };

    cursorTheme = {
      name = "Bibata-Modern-Ice";
      package = pkgs.bibata-cursors;
    };
  };

  programs.plasma = {
    fonts = {
      general = {
        family = "Inter";
        pointSize = 10;
      };

      fixedWidth = {
        family = "JetBrains Mono";
        pointSize = 10;
      };

      small = {
        family = "Inter";
        pointSize = 8;
      };
    };

    kwin.effects = {
      blur.enable = true;
      backgroundContrast.enable = true;
      translucency.enable = true;
    };

    windows = {
      decorations = "WinSur-dark";
    };

    panels = [
      {
        location = "bottom";
        height = 44;
        floating = true;

        widgets = [
          "org.kde.plasma.kickoff"
          "org.kde.plasma.icontasks"
          "org.kde.plasma.marginsseparator"
          "org.kde.plasma.systemtray"
          "org.kde.plasma.digitalclock"
        ];
      }
    ];

    desktop = {
      widgets = [
        "org.kde.plasma.digitalclock"
        "org.kde.plasma.systemmonitor"
      ];
    };
  };
}
