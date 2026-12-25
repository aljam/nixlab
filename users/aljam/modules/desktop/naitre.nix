{
  config,
  pkgs,
  ...
}:

let
  sessionVars = builtins.concatStringsSep " " [
    "PATH"
    "WAYLAND_DISPLAY"
    "DISPLAY"
    "XDG_CURRENT_DESKTOP"
    "XDG_SESSION_TYPE"
    "XDG_SESSION_DESKTOP"
    "MANGO_INSTANCE_SIGNATURE"
    "NAITRE_INSTANCE_SIGNATURE"
    "QT_QPA_PLATFORM"
    "QT_QPA_PLATFORMTHEME"
    "QT_WAYLAND_DISABLE_WINDOWDECORATION"
    "GDK_BACKEND"
    "MOZ_ENABLE_WAYLAND"
    "NIXOS_OZONE_WL"
    "ELECTRON_OZONE_PLATFORM_HINT"
    "OZONE_PLATFORM"
    "SDL_VIDEODRIVER"
    "_JAVA_AWT_WM_NONREPARENTING"
    "WINDOW_MANAGER"
  ];
  sessionBootstrap = pkgs.writeShellScript "naitre-session-bootstrap" ''
    exec > >(${pkgs.systemd}/bin/systemd-cat -t naitre-session) 2>&1
    set -x
    ${pkgs.dbus}/bin/dbus-update-activation-environment --systemd ${sessionVars}
    ${pkgs.systemd}/bin/systemctl --user import-environment ${sessionVars}
    ${pkgs.systemd}/bin/systemctl --user start naitre-session.target
  '';
in
{
  wayland.windowManager.naitre = {
    enable = true;
    modularize = {
      enable = true;
      additional = ''
        source=${config.wayland.windowManager.naitre.package}/etc/naitre/config.conf
        exec-once=${sessionBootstrap}
      '';
    };
  };
}
