{
  programs.plasma.panels = [
    {
      location = "bottom";
      height = 48;
      opacity = "translucent";
      floating = true;
      screen = "all";
      alignment = "left";

      widgets = [
        "org.kde.plasma.kicker"
        "org.kde.plasma.icontasks"
        "org.kde.plasma.systemtray"
        "org.kde.plasma.digitalclock"
      ];
    }
  ];
}
