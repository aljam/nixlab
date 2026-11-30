{
  programs.plasma.panels = [
    {
      location = "bottom";
      height = 44;
      opacity = "translucent";
      floating = true;
      screen = "all";

      widgets = [
        "org.kde.plasma.appmenu"
        "org.kde.plasma.icontasks"
        "org.kde.plasma.systemtray"
        "org.kde.plasma.digitalclock"
      ];
    }
  ];
}
