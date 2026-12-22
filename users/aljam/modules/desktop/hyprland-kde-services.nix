{ pkgs, ... }:

{
  # Plasma starts these itself; Hyprland does not. kdeconnectd is
  # D-Bus-activated by the indicator.
  wayland.windowManager.hyprland.extraLuaFiles.kde-services = {
    autoLoad = true;
    content = ''
      hl.on("hyprland.start", function()
        hl.exec_cmd("kdeconnect-indicator")
        hl.exec_cmd("${pkgs.kdePackages.polkit-kde-agent-1}/libexec/polkit-kde-authentication-agent-1")
      end)
    '';
  };
}
