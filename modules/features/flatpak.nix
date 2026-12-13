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
  # session starts `betterbird`. Keep the existing profile outside the Flatpak
  # sandbox and force the Wayland backend; the sandbox does not receive DISPLAY.
  environment.systemPackages = [
    (pkgs.writeShellScriptBin "betterbird" ''
      profile="$HOME/.config/thunderbird/d4bl3fd5.default"

      if [ -d "$profile" ]; then
        exec ${pkgs.flatpak}/bin/flatpak run \
          --env=MOZ_ENABLE_WAYLAND=1 \
          eu.betterbird.Betterbird \
          -profile "$profile" "$@"
      fi

      exec ${pkgs.flatpak}/bin/flatpak run \
        --env=MOZ_ENABLE_WAYLAND=1 \
        eu.betterbird.Betterbird "$@"
    '')
  ];

  # Declarative Flatpak overrides for Fightcade
  services.flatpak.overrides = {
    "eu.betterbird.Betterbird" = {
      context.sockets = [
        "wayland"
        "fallback-x11"
        "cups"
        "pcsc"
        "pulseaudio"
      ];
      context.filesystems = [
        "${config.users.users.aljam.home}/.config/thunderbird:rw"
      ];
      environment.MOZ_ENABLE_WAYLAND = "1";
    };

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
