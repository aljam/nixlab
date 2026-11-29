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
    colorScheme = "dark";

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

  programs.plasma.fonts = {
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
}
