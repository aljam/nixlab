{
  programs.plasma.panels = [
    {
      location = "bottom";
      height = 48;
      opacity = "translucent";
      floating = true;
      screen = "all";
      alignment = "left";
      lengthMode = "fit";

      widgets = [
        "org.kde.plasma.appmenu"
        "org.kde.plasma.icontasks"
        "org.kde.plasma.systemtray"
        "org.kde.plasma.digitalclock"
      ];
    }
  ];
}
