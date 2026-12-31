{
  config,
  lib,
  ...
}:
let
  cfg = config.modules.features.homepage;
  domain = config.networking.myDomain;

  mkLink = name: service: description: icon: {
    ${name} = {
      inherit description icon;
      href = "https://${service}.${domain}";
    };
  };

  ddgIcon = host: "https://icons.duckduckgo.com/ip3/${host}.ico";

  mkExternalLink = name: href: description: icon: {
    ${name} = {
      inherit description href icon;
    };
  };

  # Reproduce the visual language of derezzed.info: near-black violet
  # background, cyan foreground, magenta/yellow accents, scanlines, vignette,
  # neon wireframe grid, and translucent sharp-cornered panels.
  derezzedCss = ''
    :root {
      color-scheme: dark;
      --dz-bg: #0a0612;
      --dz-fg: #00f0ff;
      --dz-muted: #8b7bd8;
      --dz-accent: #ff2bd6;
      --dz-accent2: #ffe600;
      --dz-border: #2a1a4a;
      --dz-panel: rgba(14, 8, 28, 0.82);
    }

    body {
      background:
        radial-gradient(ellipse 70% 28% at 50% 68%, rgba(255, 230, 0, 0.16), transparent 70%),
        radial-gradient(ellipse 95% 38% at 50% 78%, rgba(255, 43, 214, 0.30), transparent 72%),
        radial-gradient(ellipse 120% 60% at 50% 110%, rgba(255, 43, 214, 0.18), transparent 60%),
        radial-gradient(ellipse 90% 50% at 50% -10%, rgba(0, 240, 255, 0.12), transparent 60%),
        var(--dz-bg) !important;
      color: var(--dz-fg) !important;
      font-family: "JetBrains Mono", "Fira Code", "Cascadia Code", ui-monospace, Menlo, Consolas, monospace !important;
      line-height: 1.6;
    }

    /* Scanline overlay. */
    body::before {
      content: "";
      position: fixed;
      inset: 0;
      pointer-events: none;
      z-index: 9998;
      background: repeating-linear-gradient(
        to bottom,
        transparent 0px,
        transparent 2px,
        rgba(0, 0, 0, 0.32) 3px,
        rgba(0, 0, 0, 0.32) 4px
      );
    }

    /* Center vignette. */
    body::after {
      content: "";
      position: fixed;
      inset: 0;
      pointer-events: none;
      z-index: 9997;
      background: radial-gradient(ellipse at center, transparent 55%, rgba(0, 0, 0, 0.60) 100%);
    }

    /* Neon perspective grid. */
    .fixed::before {
      content: "";
      position: fixed;
      left: -50%;
      right: -50%;
      bottom: -5%;
      height: 75%;
      pointer-events: none;
      z-index: 0;
      background:
        repeating-linear-gradient(to right, rgba(0, 240, 255, 0.70) 0 1.5px, transparent 1.5px 72px),
        repeating-linear-gradient(to bottom, rgba(255, 43, 214, 0.58) 0 1.5px, transparent 1.5px 36px);
      transform: perspective(420px) rotateX(62deg);
      transform-origin: bottom center;
      filter: drop-shadow(0 0 2px rgba(0, 240, 255, 0.55)) drop-shadow(0 0 5px rgba(255, 43, 214, 0.28));
      -webkit-mask-image: linear-gradient(to top, black 10%, rgba(0, 0, 0, 0.82) 46%, transparent 88%);
      mask-image: linear-gradient(to top, black 10%, rgba(0, 0, 0, 0.82) 46%, transparent 88%);
      animation: dz-wireframe-drift 8s linear infinite;
    }

    .fixed::after {
      content: "";
      position: fixed;
      inset: 0;
      pointer-events: none;
      z-index: 0;
      background: repeating-linear-gradient(
        to bottom,
        transparent 0px,
        transparent 84px,
        rgba(0, 240, 255, 0.07) 84px,
        rgba(0, 240, 255, 0.07) 86px,
        transparent 86px,
        transparent 172px,
        rgba(255, 43, 214, 0.05) 172px,
        rgba(255, 43, 214, 0.05) 175px
      );
      animation: dz-wireframe-glitch 3.2s steps(1) infinite;
    }

    /* Retro sun. Homepage has no extra DOM node for an unmasked halo, so
       the bloom lives on this pseudo-element and the retro bands are
       painted as a repeating gradient instead of a clipping mask. */
    body > .fixed::after {
      content: "";
      position: fixed;
      left: 50%;
      bottom: 32%;
      width: min(46vw, 340px);
      height: min(46vw, 340px);
      transform: translateX(-50%);
      pointer-events: none;
      z-index: 0;
      border-radius: 50%;
      background:
        repeating-linear-gradient(
          to bottom,
          transparent 0px,
          transparent 14px,
          rgba(10, 6, 18, 0.88) 14px,
          rgba(10, 6, 18, 0.88) 20px
        ),
        linear-gradient(to bottom, var(--dz-accent2) 0%, var(--dz-accent) 55%, #ff2b6b 100%);
      box-shadow:
        0 0 24px 6px rgba(255, 230, 0, 0.55),
        0 0 64px 18px rgba(255, 43, 214, 0.58),
        0 0 140px 42px rgba(255, 43, 107, 0.34),
        0 52px 130px 20px rgba(255, 43, 214, 0.30);
      opacity: 1;
    }

    @keyframes dz-wireframe-drift {
      from { background-position: 0 0, 0 0; }
      to { background-position: 0 0, 0 36px; }
    }

    @keyframes dz-wireframe-glitch {
      0%, 100% { transform: translateX(0); opacity: 1; }
      7% { transform: translateX(-14px); opacity: 0.55; }
      9% { transform: translateX(9px); opacity: 1; }
      38% { transform: translateX(0); opacity: 1; }
      40% { transform: translateX(18px); opacity: 0.4; }
      43% { transform: translateX(-6px); opacity: 0.9; }
      44% { transform: translateX(0); opacity: 1; }
      71% { transform: translateX(0); opacity: 1; }
      73% { transform: translateX(-22px); opacity: 0.5; }
      76% { transform: translateX(4px); opacity: 1; }
    }

    /* Make dashboard panels match the central Derezzed terminal panel. */
    .services-group,
    .information,
    .widget,
    .search,
    .releases,
    .bookmark,
    .service-card {
      background: var(--dz-panel) !important;
      border: 1px solid var(--dz-border) !important;
      border-radius: 2px !important;
      box-shadow:
        0 0 18px rgba(0, 240, 255, 0.28),
        0 0 42px rgba(255, 43, 214, 0.18),
        inset 0 0 22px rgba(0, 240, 255, 0.06) !important;
      color: var(--dz-muted) !important;
    }

    .service-card,
    .bookmark,
    .widget {
      transition: border-color 0.15s ease, box-shadow 0.15s ease, color 0.15s ease !important;
    }

    .service-card:hover,
    .bookmark:hover,
    .widget:hover {
      border-color: var(--dz-accent2) !important;
      box-shadow:
        0 0 18px rgba(0, 240, 255, 0.28),
        0 0 42px rgba(255, 43, 214, 0.18) !important;
    }

    .service-card .service-name,
    .bookmark .bookmark-name,
    h1,
    h2,
    h3 {
      color: var(--dz-fg) !important;
      text-shadow: 0 0 6px rgba(0, 240, 255, 0.55) !important;
    }

    .service-card .service-description,
    .service-card .text-theme-500,
    .bookmark .text-theme-500,
    .information,
    .widget,
    p,
    span,
    div {
      color: var(--dz-muted) !important;
    }

    .service-card .service-name,
    .bookmark .bookmark-name,
    h1,
    h2,
    h3 {
      color: var(--dz-fg) !important;
    }

    a {
      color: var(--dz-fg) !important;
      text-decoration: none !important;
      border-bottom: 1px solid var(--dz-border) !important;
      transition: color 0.15s ease, text-shadow 0.15s ease, border-color 0.15s ease !important;
    }

    a:hover {
      color: var(--dz-accent2) !important;
      border-bottom-color: var(--dz-accent2) !important;
      text-shadow: 0 0 6px rgba(255, 230, 0, 0.8) !important;
    }

    input,
    select,
    textarea {
      background: var(--dz-panel) !important;
      border: 1px solid var(--dz-border) !important;
      border-radius: 2px !important;
      color: var(--dz-fg) !important;
      font-family: inherit !important;
    }

    input:focus,
    select:focus,
    textarea:focus {
      border-color: var(--dz-accent) !important;
      box-shadow: 0 0 8px rgba(255, 43, 214, 0.45) !important;
      outline: none !important;
    }

    button,
    [role="button"] {
      background: transparent !important;
      border: 1px solid var(--dz-border) !important;
      border-radius: 2px !important;
      color: var(--dz-muted) !important;
      font-family: inherit !important;
    }

    button:hover,
    [role="button"]:hover {
      color: var(--dz-accent2) !important;
      border-color: var(--dz-accent2) !important;
      box-shadow: 0 0 8px rgba(255, 230, 0, 0.35) !important;
    }

    @media (prefers-reduced-motion: reduce) {
      .fixed::before,
      .fixed::after {
        animation: none;
      }
    }
  '';
in
{
  options.modules.features.homepage.enable = lib.mkEnableOption "Homepage dashboard";

  config = lib.mkIf cfg.enable {
    # HAProxy reaches Homepage through the Kanidm nginx on 8090. Port 8082
    # stays off proxyBackendPorts and is listed in internalOnlyPorts.
    roles.security.systemdHardenedServices = [ "homepage-dashboard" ];

    services.homepage-dashboard = {
      enable = true;

      # Homepage rejects requests with an unlisted Host header. It listens on
      # loopback (sso-forward-auth.nix), so only the public hostname arrives.
      allowedHosts = "home.${domain}";

      settings = {
        title = "Derezzed";
        theme = "dark";
        color = "violet";
        headerStyle = "clean";
        layout = {
          "General" = {
            style = "row";
            columns = 3;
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
            (mkExternalLink "Derezzed" "https://${domain}" "Personal Site" (ddgIcon domain))
            (mkLink "Urbit" "urbit" "Urbit" (ddgIcon "urbit.${domain}"))
            (mkLink "Forgejo" "git" "Private Git Mirror" "forgejo.png")
            (mkLink "SearXNG" "search" "Metasearch" "searxng.png")
            (mkLink "Paperless" "paperless" "Document Archive" "paperless.png")
            (mkLink "Miniflux" "miniflux" "RSS Reader" "miniflux.png")
            (mkLink "Linkding" "bookmarks" "Bookmarks" "linkding.png")
          ];
        }

        {
          "Media & Requests" = [
            (mkLink "Jellyfin" "jellyfin" "Media Streaming" "jellyfin.png")
            (mkLink "Seerr" "seerr" "Media Requests" "seerr.png")
            (mkLink "PeerTube" "peertube" "Self-hosted Video" "peertube.png")
            (mkLink "Radio" "radio" "Internet Radio" (ddgIcon "radio.${domain}"))
            (mkLink "Immich" "photos" "Photos & Videos" "immich.png")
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
            (mkLink "Cleanuparr" "cleanuparr" "Download Queue Cleaner" "cleanuparr.png")
            (mkLink "qBittorrent" "qb" "Torrent Client" "qbittorrent.png")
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
            (mkLink "Uptime Kuma" "status" "Uptime Monitoring" "uptime-kuma.png")
          ];
        }
      ];
    };
  };
}
