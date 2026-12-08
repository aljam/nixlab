{
  config,
  lib,
  pkgs,
  ...
}:

{
  systemd.user.services.fix-kde-displays = {
    Unit = {
      Description = "Enforce the KDE TV-left and monitor-right display layout";
      After = [ "graphical-session-pre.target" ];
      PartOf = [ "graphical-session.target" ];
    };

    Service = {
      Type = "oneshot";
      ExecStart =
        "${pkgs.kdePackages.kscreen}/bin/kscreen-doctor "
        + "output.HDMI-A-1.position.0,0 "
        + "output.DP-2.position.3840,0";
      Restart = "on-failure";
      RestartSec = "2s";
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };
}
