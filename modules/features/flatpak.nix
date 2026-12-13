{
  config,
  pkgs,
  ...
}:

{
  services.flatpak = {
    enable = true;
    update = {
      auto = {
        enable = true;
      };
    };
    remotes = [
      {
        name = "flathub";
        location = "https://flathub.org/repo/flathub.flatpakrepo";
      }
      {
        name = "appcenter";
        location = "https://flatpak.elementary.io/repo";
      }
    ];
    packages = [
      {
        appId = "org.vinegarhq.Sober";
        origin = "flathub";
      }
      {
        appId = "eu.betterbird.Betterbird";
        origin = "flathub";
      }
      "com.github.PintaProject.Pinta"
      "com.fightcade.Fightcade"
    ];
  };

  # Flatpak exports the app as `eu.betterbird.Betterbird`, but the Hyprland
  # session starts `betterbird`. Provide the expected command for every
  # desktop host without duplicating a Flatpak-specific launch line.
  environment.systemPackages = [
    (pkgs.writeShellScriptBin "betterbird" ''
      exec ${pkgs.flatpak}/bin/flatpak run eu.betterbird.Betterbird "$@"
    '')
  ];

  # Declarative Flatpak overrides for Fightcade
  services.flatpak.overrides = {
    "com.fightcade.Fightcade" = {
      context.sockets = [
        "x11"
        "wayland"
      ];
      environment = {
        USE_DXVK = "true";
        ELECTRON_OZONE_PLATFORM_HINT = "auto";
      };
    };

    # OpenDeck fails under the system-wide X11-only override;
    # force its native Wayland socket instead.
    "me.amankhanna.opendeck" = {
      context.sockets = [
        "wayland"
      ];
    };
  };
}
