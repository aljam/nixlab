{ lib, pkgs, ... }:

{
  # Plasma already has its own device notifier and udisks2 comes from
  # services.desktopManager.plasma6. This adds udiskie (tray, notifications,
  # automount) to the two non-Plasma sessions.
  services.udiskie.enable = true;

  # naitre: only start it from naitre-session.target, so Plasma sessions do not
  # get a second notifier from graphical-session.target.
  systemd.user.services.udiskie.Install.WantedBy = lib.mkForce [ "naitre-session.target" ];

  # Hyprland: same pattern as hyprland-kde-services.nix.
  wayland.windowManager.hyprland.extraLuaFiles.udiskie = {
    autoLoad = true;
    content = ''
      hl.on("hyprland.start", function()
        hl.exec_cmd("${pkgs.udiskie}/bin/udiskie")
      end)
    '';
  };
}
