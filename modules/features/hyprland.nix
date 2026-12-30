{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

{
  options.modules.features.hyprland.enable =
    lib.mkEnableOption "Hyprland session support on the desktops";

  config = lib.mkIf config.modules.features.hyprland.enable {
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

    services.displayManager.sddm.theme = lib.mkDefault "breeze";

    # udisks2 backend that Dolphin/Solid use to mount disks from a Hyprland
    # session. KDE Connect is enabled by the desktop role.
    services.udisks2.enable = lib.mkDefault true;

    security.pam.services.hyprlock = { };

    # Unlock the default KWallet when SDDM authenticates the session. Plasma 6
    # already enables the equivalent rule for the `login` PAM service; SDDM has
    # its own service, so Hyprland sessions need this explicit rule.
    security.pam.services.sddm.kwallet = {
      enable = true;
      package = pkgs.kdePackages.kwallet-pam;
    };

    xdg.portal.config.hyprland.default = [
      "hyprland"
      "gtk"
    ];

    environment.sessionVariables = {
      # Make Qt/KDE applications use kdeglobals under Hyprland, so the Plasma
      # color scheme and KWallet integration apply outside a Plasma session.
      QT_QPA_PLATFORMTHEME = "kde";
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
      wf-recorder
      kdePackages.kio-extras
      kdePackages.partitionmanager
      (pkgs.writeTextDir "share/sddm/themes/breeze/theme.conf.user" ''
        [General]
        background=/var/lib/sddm/wallpaper
      '')
    ];
  };
}
