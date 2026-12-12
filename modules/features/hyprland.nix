{
  inputs,
  config,
  lib,
  pkgs,
  ...
}:

{
  home-manager.users.aljam.imports = [ ../../users/aljam/home-gui.nix ];

  programs.hyprland = {
    enable = lib.mkDefault true;
    withUWSM = lib.mkDefault true;
    xwayland.enable = lib.mkDefault true;

    package = lib.mkDefault inputs.hyprland.packages.${pkgs.stdenv.hostPlatform.system}.hyprland;
    portalPackage =
      lib.mkDefault
        inputs.hyprland.packages.${pkgs.stdenv.hostPlatform.system}.xdg-desktop-portal-hyprland;
  };

  services.displayManager.sddm = {
    enable = lib.mkDefault true;
    wayland.enable = lib.mkDefault true;
    theme = lib.mkDefault "breeze";
  };

  services.desktopManager.plasma6.enable = lib.mkDefault true;

  security.pam.services.hyprlock = { };

  xdg.portal.config.hyprland.default = [
    "hyprland"
    "gtk"
  ];

  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    LOOKINGLASS_HTTP_PORT = "8181";
  };

  # SDDM runs as its own user, so it cannot reliably read wallpapers directly
  # from /home/aljam. Copy a randomly selected wallpaper to a root-owned path.
  systemd.services.sddm-wallpaper = {
    description = "Select a random wallpaper for the SDDM login screen";
    wantedBy = [ "display-manager.service" ];
    before = [ "display-manager.service" ];

    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };

    script = ''
      mkdir -p /var/lib/sddm
      wallpaper=$(find /home/aljam/Pictures/bg -maxdepth 1 -type f \
        \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \) \
        | shuf -n 1)

      if [ -n "$wallpaper" ]; then
        install -m 0644 "$wallpaper" /var/lib/sddm/wallpaper
      fi
    '';
  };

  environment.systemPackages = with pkgs; [
    brightnessctl
    wl-clipboard
    grim
    slurp
    wf-recorder
    (pkgs.writeTextDir "share/sddm/themes/breeze/theme.conf.user" ''
      [General]
      background=/var/lib/sddm/wallpaper
    '')
  ];
}
