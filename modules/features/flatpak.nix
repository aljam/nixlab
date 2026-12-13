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
      profile_root="$HOME/.config/thunderbird"
      profile=""

      if [ -f "$profile_root/profiles.ini" ]; then
        profile="$(
          awk '
            /^\[Profile[0-9]+\]/ {
              if (default && path) { print path; found = 1; exit }
              path = ""
              default = 0
            }
            /^Path=/ { path = substr($0, 6) }
            /^Default=1/ { default = 1 }
            END { if (!found && default && path) print path }
          ' "$profile_root/profiles.ini"
        )"
      fi

      if [ -z "$profile" ]; then
        profile="$(find "$profile_root" -maxdepth 1 -type d -name '*.default*' -print -quit 2>/dev/null)"
      fi

      case "$profile" in
        /*) ;;
        "") ;;
        *) profile="$profile_root/$profile" ;;
      esac

      if [ -n "$profile" ] && [ -d "$profile" ]; then
        exec ${pkgs.flatpak}/bin/flatpak run \
          --env=MOZ_ENABLE_WAYLAND=1 \
          eu.betterbird.Betterbird \
          -profile "$profile" "$@"
      fi

      exec ${pkgs.flatpak}/bin/flatpak run \
        --env=MOZ_ENABLE_WAYLAND=1 \
        eu.betterbird.Betterbird "$@"
    '')

    # Install this at the system level so it appears before Flatpak's exported
    # entry in XDG_DATA_DIRS. Rofi keeps the first entry with a given desktop
    # file ID, so a Home Manager entry can lose to the Flatpak export.
    (pkgs.makeDesktopItem {
      name = "Betterbird";
      desktopName = "eu.betterbird.Betterbird.desktop";
      exec = "betterbird %u";
      icon = "eu.betterbird.Betterbird";
      genericName = "Mail Client";
      comment = "Fine-tuned version of Mozilla Thunderbird";
      categories = [
        "Network"
        "Email"
        "Office"
      ];
      mimeTypes = [
        "message/rfc822"
        "x-scheme-handler/mailto"
        "application/x-xpinstall"
      ];
      terminal = false;
    })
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
