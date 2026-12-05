{
  config,
  lib,
  pkgs,
  inputs,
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
  };

  services.desktopManager.plasma6.enable = lib.mkDefault true;

  security.pam.services.hyprlock = { };

  xdg.portal.config.hyprland.default = [
    "hyprland"
    "gtk"
  ];

  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
  };

  environment.systemPackages = with pkgs; [
    wl-clipboard
    grim
    slurp
    wf-recorder
  ];
}
