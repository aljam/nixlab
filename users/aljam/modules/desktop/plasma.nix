{
  config,
  lib,
  osConfig,
  ...
}:

{
  xdg.dataFile."icons/hicolor/256x256/apps/copland.png".source =
    config.lib.file.mkOutOfStoreSymlink "/home/aljam/Pictures/copland.png";

  programs.plasma.session.sessionRestore.restoreOpenApplicationsOnLogin = "onLastLogout";

  programs.plasma.workspace.wallpaperSlideShow = {
    path = "${config.home.homeDirectory}/Pictures/bg";
    interval = 300;
  };

  programs.plasma.window-rules = lib.optionals (osConfig.networking.hostName == "navi") [
    {
      description = "Place normal windows on the ultrawide";
      match = {
        window-types = [ "normal" ];
      };
      apply = {
        screen = {
          value = 1;
          apply = "force";
        };
      };
    }
  ];

  programs.plasma.panels = [
    {
      location = "bottom";
      height = 48;
      opacity = "translucent";
      floating = true;
      screen = if osConfig.networking.hostName == "navi" then 0 else "all";
      alignment = "left";

      widgets = [
        {
          kicker = {
            icon = "copland";
          };
        }
        "org.kde.plasma.icontasks"
        "org.kde.plasma.systemtray"
        "org.kde.plasma.digitalclock"
      ];
    }
  ];
}
