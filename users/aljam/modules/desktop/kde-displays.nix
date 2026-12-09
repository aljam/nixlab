{
  config,
  lib,
  pkgs,
  ...
}:

{
  systemd.user.services.fix-kde-displays = {
    Unit = {
      Description = "Enforce the KDE TV-left and ultrawide-right display layout";
      After = [ "graphical-session-pre.target" ];
      PartOf = [ "graphical-session.target" ];
    };

    Service = {
      Type = "oneshot";
      ExecStart =
        "${pkgs.kdePackages.libkscreen}/bin/kscreen-doctor "
        + "output.HDMI-A-1.mode.2 "
        + "output.HDMI-A-1.position.0,0 "
        + "output.HDMI-A-1.primary.0 "
        + "output.DP-2.mode.46 "
        + "output.DP-2.position.4096,0 "
        + "output.DP-2.primary.1";
      Restart = "on-failure";
      RestartSec = "2s";
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };
}
