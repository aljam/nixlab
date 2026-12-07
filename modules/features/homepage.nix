{
  config,
  lib,
  mkSecret,
  ...
}:
let
  cfg = config.modules.features.homepage;

  mkLink = name: service: description: icon: {
    ${name} = {
      inherit description icon;
      href = "https://${service}.derezzed.info";
    };
  };

  mkExternalLink = name: href: description: icon: {
    ${name} = {
      inherit description href icon;
    };
  };

  derezzedCss = ''
    :root {
      color-scheme: dark;
    }

    body {
      background:
        radial-gradient(ellipse 120% 60% at 50% 110%, rgba(255, 43, 214, 0.18), transparent 60%),
        radial-gradient(ellipse 90% 50% at 50% -10%, rgba(0, 240, 255, 0.12), transparent 60%),
        #0a0612 !important;
      color: #00f0ff !important;
      font-family: "JetBrains Mono", "Fira Code", "Cascadia Code", ui-monospace, Menlo, Consolas, monospace !important;
    }

    #page-wrapper,
    .homepage {
      background: transparent !important;
    }

    .card,
    .information,
    .widget,
    .service,
    .bookmark,
    .group {
      background: rgba(14, 8, 28, 0.82) !important;
      border: 1px solid #2a1a4a !important;
      border-radius: 2px !important;
      box-shadow:
        0 0 18px rgba(0, 240, 255, 0.18),
        0 0 42px rgba(255, 43, 214, 0.10),
        inset 0 0 22px rgba(0, 240, 255, 0.05) !important;
      color: #8b7bd8 !important;
    }

    .card:hover,
    .service:hover,
    .bookmark:hover {
      border-color: #ffe600 !important;
      box-shadow:
        0 0 18px rgba(0, 240, 255, 0.28),
        0 0 42px rgba(255, 43, 214, 0.18) !important;
    }

    h1,
    h2,
    h3,
    .title,
    .service-name,
    .bookmark-name {
      color: #00f0ff !important;
      text-shadow: 0 0 6px rgba(0, 240, 255, 0.55) !important;
    }

    a,
    .text-primary,
    .text-blue-500 {
      color: #00f0ff !important;
    }

    a:hover {
      color: #ffe600 !important;
      text-shadow: 0 0 6px rgba(255, 230, 0, 0.8) !important;
    }

    .text-muted,
    .description,
    .service-description {
      color: #8b7bd8 !important;
    }

    .accent,
    .text-pink-500,
    .text-fuchsia-500 {
      color: #ff2bd6 !important;
      text-shadow: 0 0 6px rgba(255, 43, 214, 0.7) !important;
    }

    input,
    select,
    textarea {
      background: rgba(14, 8, 28, 0.82) !important;
      border: 1px solid #2a1a4a !important;
      color: #00f0ff !important;
    }

    input:focus,
    select:focus,
    textarea:focus {
      border-color: #ff2bd6 !important;
      box-shadow: 0 0 8px rgba(255, 43, 214, 0.45) !important;
    }

    button,
    .button,
    [role="button"] {
      border: 1px solid #2a1a4a !important;
      color: #8b7bd8 !important;
    }

    button:hover,
    .button:hover,
    [role="button"]:hover {
      color: #ffe600 !important;
      border-color: #ffe600 !important;
      box-shadow: 0 0 8px rgba(255, 230, 0, 0.35) !important;
    }

    body::before {
      content: "";
      position: fixed;
      inset: 0;
      pointer-events: none;
      z-index: 9999;
      background: repeating-linear-gradient(
        to bottom,
        transparent 0px,
        transparent 2px,
        rgba(0, 0, 0, 0.18) 3px,
        rgba(0, 0, 0, 0.18) 4px
      );
    }
  '';
in
{
  options.modules.features.homepage.enable = lib.mkEnableOption "Homepage dashboard";

  config = lib.mkIf cfg.enable {
    # Allow the pfSense HAProxy gateway to reach the dashboard backend.
    networking.proxyBackendPorts = [ 8082 ];

    # Homepage uses a systemd DynamicUser, so its authentication environment
    # is rendered as a root-owned SOPS template. Systemd reads it before
    # dropping privileges; the dashboard process never receives the plaintext
    # secret file directly.
    sops.secrets = {
      homepage_auth_password = mkSecret {
        name = "homepage_auth_password";
        sopsFile = ../../secrets/homepage.yaml;
        owner = "root";
        group = "root";
        restartUnits = [ "homepage-dashboard.service" ];
      };

      homepage_auth_secret = mkSecret {
        name = "homepage_auth_secret";
        sopsFile = ../../secrets/homepage.yaml;
        owner = "root";
        group = "root";
        restartUnits = [ "homepage-dashboard.service" ];
      };
    };

    sops.templates.homepage-auth-env = {
      owner = "root";
      group = "root";
      mode = "0400";
      content = ''
        HOMEPAGE_AUTH_ENABLED=true
        HOMEPAGE_AUTH_SECRET=${config.sops.placeholder.homepage_auth_secret}
        HOMEPAGE_EXTERNAL_URL=https://home.derezzed.info
        HOMEPAGE_AUTH_PASSWORD=${config.sops.placeholder.homepage_auth_password}
      '';
    };

    services.homepage-dashboard = {
      enable = true;

      environmentFiles = [
        config.sops.templates.homepage-auth-env.path
      ];

      # Homepage rejects requests with an unlisted Host header. Allow the
      # public HAProxy hostname and the direct LAN backend address.
      allowedHosts = "home.derezzed.info,192.168.1.2:8082";

      settings = {
        title = "Derezzed";
        theme = "dark";
        color = "violet";
        headerStyle = "clean";
        layout = {
          "General" = {
            style = "row";
            columns = 2;
          };

          "Media & Requests" = {
            style = "row";
            columns = 4;
          };

          "Downloads" = {
            style = "row";
            columns = 4;
          };

          "Identity / communication" = {
            style = "row";
            columns = 3;
          };

          "Monitoring" = {
            style = "row";
            columns = 3;
          };
        };
      };

      customCSS = derezzedCss;

      # The NixOS Homepage module expects a list of service groups. Each
      # service must be keyed by its display name.
      services = [
        {
          "General" = [
            (mkExternalLink "Derezzed" "https://derezzed.info" "Personal Site" "https://icons.duckduckgo.com/ip3/derezzed.info.ico")
            (mkLink "Urbit" "urbit" "Urbit" "https://icons.duckduckgo.com/ip3/urbit.derezzed.info.ico")
          ];
        }

        {
          "Media & Requests" = [
            (mkLink "Jellyfin" "jellyfin" "Media Streaming" "jellyfin.png")
            (mkLink "Seerr" "seerr" "Media Requests" "seerr.png")
            (mkLink "PeerTube" "peertube" "Self-hosted Video" "peertube.png")
            (mkLink "Radio" "radio" "Internet Radio" "https://icons.duckduckgo.com/ip3/radio.derezzed.info.ico")
          ];
        }

        {
          "Downloads" = [
            (mkLink "Sonarr" "sonarr" "TV Automation" "sonarr.png")
            (mkLink "Radarr" "radarr" "Movie Automation" "radarr.png")
            (mkLink "Prowlarr" "prowlarr" "Indexer Management" "prowlarr.png")
            (mkLink "Bazarr" "bazarr" "Bazarr Subtitles" "bazarr.png")
            (mkLink "Lidarr" "lidarr" "Music Automation" "lidarr.png")
            (mkLink "Autobrr" "autobrr" "Release Automation" "autobrr.png")
            (mkLink "Recyclarr" "recyclarr" "Sonarr/Radarr Quality Profiles" "recyclarr.png")
          ];
        }

        {
          "Identity / communication" = [
            (mkLink "Vaultwarden" "vault" "Password Manager" "vaultwarden.png")
            (mkLink "Matrix" "matrix" "Chat" "matrix.png")
            (mkLink "Matrix RTC" "rtc" "Voice & Video" "matrix.png")
          ];
        }

        {
          "Monitoring" = [
            (mkLink "Grafana" "grafana" "Dashboards" "grafana.png")
          ];
        }
      ];
    };
  };
}
