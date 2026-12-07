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
        color = "slate";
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
