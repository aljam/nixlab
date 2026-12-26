{ ... }:

{
  imports = [
    ./modules/core/opencode.nix
    ./modules/desktop/apps.nix
    ./modules/desktop/hyprland.nix
    ./modules/desktop/naitre.nix
    ./modules/desktop/naitre-kde-services.nix
    ./modules/desktop/hyprland-kde-services.nix
    ./modules/desktop/hyprland-plugin-patch.nix
    ./modules/desktop/hyprland-vdesk-bar.nix
    ./modules/desktop/kitty.nix
    ./modules/desktop/obs.nix
    ./modules/desktop/plasma-translucency.nix
    ./modules/desktop/plasma.nix
    ./modules/desktop/pulsemeeter.nix
    ./modules/desktop/rice-polish.nix
    ./modules/desktop/udiskie.nix
    ./modules/desktop/winsur-dark.nix
  ];

  xdg.enable = true;

  # Battery, charger and peripheral-battery alerts as desktop notifications.
  # UPower is already on: the Plasma module enables it.
  services.poweralertd.enable = true;
}
