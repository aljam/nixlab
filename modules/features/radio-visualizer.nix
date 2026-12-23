{
  lib,
  config,
  pkgs,
  ...
}:
let
  cfg = config.modules.features.radio-visualizer;
  radioStations = config.modules.features.radio.stations;
  visualizerHtml = builtins.readFile ./radio-visualizer.html;
  # Pin the same Butterchurn builds the page used from jsDelivr, and serve them
  # from this origin so the radio page never loads unverified third-party JS.
  butterchurnJs = pkgs.fetchurl {
    url = "https://cdn.jsdelivr.net/npm/butterchurn@2.6.7/lib/butterchurn.min.js";
    hash = "sha256-TmdCG8GNSPrEpv9OaeJ3j3cHN/vdTjI0ONoVQIW0gY0=";
  };
  butterchurnPresetsJs = pkgs.fetchurl {
    url = "https://cdn.jsdelivr.net/npm/butterchurn-presets@2.4.7/lib/butterchurnPresets.min.js";
    hash = "sha256-E2x0aDau9t/4ofapPt5Ix7vk2ifS9E3mtZ68Vv/vyhA=";
  };
  visualizerRoot = pkgs.runCommand "radio-visualizer" { } ''
    mkdir -p $out
    cp ${pkgs.writeText "index.html" visualizerHtml} $out/index.html
    cp ${butterchurnJs} $out/butterchurn.min.js
    cp ${butterchurnPresetsJs} $out/butterchurnPresets.min.js
  '';

  # The visualizer fetches this list to populate its station dropdown.
  stationsJson = pkgs.writeText "stations.json" (
    builtins.toJSON (lib.mapAttrsToList (name: _: name) radioStations)
  );

  # Extended M3U with the station name as both playlist and entry title. The title
  # is ASCII and matches the Icecast stream name, so players that show the playlist
  # entry, the stream headers or the in-stream title all agree. VLC splits
  # "Artist - Title" at the hyphen, so it shows Derezzed Radio / station.
  mkPlaylist =
    {
      file,
      label,
      mount,
      coverStation,
    }:
    pkgs.writeText file ''
      #EXTM3U
      #PLAYLIST:Derezzed Radio - ${label}
      #EXTIMG:https://radio.${config.networking.myDomain}/covers/current-${coverStation}.jpg
      #EXTINF:-1,Derezzed Radio - ${label}
      https://radio.${config.networking.myDomain}/${mount}
    '';

  # One downloadable M3U per station; it points at that station's Icecast
  # mount so music apps and players open the selected genre directly.
  stationPlaylists = lib.mapAttrs (
    name: _:
    mkPlaylist {
      file = "${name}.m3u";
      label = name;
      mount = name;
      coverStation = name;
    }
  ) radioStations;

  # The combined-library playlist points at the legacy /stream mount.
  allMusicPlaylist = mkPlaylist {
    file = "all-music.m3u";
    label = "All Music";
    mount = "stream";
    coverStation = "default";
  };

  listenAddress = config.networking.servicesBindAddress;
  nowPlayingDir = "/run/radio";

  # Icecast reads a request into a 4 KiB buffer, so the browser's SSO cookies for
  # .derezzed.info make it drop the request and nginx answers 502. Icecast needs
  # neither cookies nor credentials from listeners.
  icecastProxyConfig = ''
    # Keep the live response streaming end-to-end. In particular, do not let
    # nginx or an intermediary buffer a car stereo's connection.
    proxy_http_version 1.1;
    proxy_set_header Connection "";
    proxy_set_header Host $host;
    proxy_set_header Cookie "";
    proxy_set_header Authorization "";
    proxy_set_header Accept-Encoding "";
    proxy_request_buffering off;
    proxy_buffering off;
    proxy_cache off;
    proxy_connect_timeout 5s;
    proxy_read_timeout 3600s;
    proxy_send_timeout 3600s;
    gzip off;
    add_header Access-Control-Allow-Origin "*" always;
  '';
in
{
  options.modules.features.radio-visualizer.enable =
    lib.mkEnableOption "Butterchurn visualizer for the Icecast radio";

  config = lib.mkIf cfg.enable {
    # The pfSense HAProxy gateway terminates public TLS and forwards to this
    # LAN-only backend. Do not enable direct HTTP/HTTPS ingress here.
    # Port 8090 is shared with sso-forward-auth, which owns the allow-list
    # entry when that module is enabled. Duplicates in proxyBackendPorts are
    # refused, so this module opens the port only when SSO is off.
    networking.proxyBackendPorts = lib.mkIf (
      !(lib.attrByPath [ "modules" "features" "sso-forward-auth" "enable" ] false config)
    ) [ 8090 ];

    services.nginx = {
      enable = true;
      virtualHosts."radio-backend" = {
        # Not the default server: the forward-auth vhosts share port 8090.
        serverName = "radio.${config.networking.myDomain}";
        serverAliases = [
          "127.0.0.1"
          listenAddress
        ];
        listen = [
          {
            addr = listenAddress;
            port = 8090;
          }
          {
            # Allow the local HAProxy backend to reach the visualizer.
            addr = "127.0.0.1";
            port = 8090;
          }
        ];
        # Radio never reads cookies. The oauth2-proxy cookie is scoped to
        # .derezzed.info so one Kanidm sign-in covers the protected apps;
        # Icecast already drops Cookie on stream proxying because its request
        # buffer is 4 KiB.
        extraConfig = ''
          proxy_set_header Cookie "";
        '';

        locations = {
          "= /" = {
            root = visualizerRoot;
            tryFiles = "/index.html =404";
          };

          "= /index.html" = {
            root = visualizerRoot;
          };

          "= /butterchurn.min.js" = {
            root = visualizerRoot;
            extraConfig = ''
              default_type application/javascript;
            '';
          };

          "= /butterchurnPresets.min.js" = {
            root = visualizerRoot;
            extraConfig = ''
              default_type application/javascript;
            '';
          };

          "= /stations.json" = {
            alias = "${stationsJson}";
            extraConfig = ''
              default_type application/json;
              add_header Cache-Control "no-store";
            '';
          };

          "= /all-music.m3u" = {
            alias = "${allMusicPlaylist}";
            extraConfig = ''
              default_type audio/x-mpegurl;
              add_header Content-Disposition 'attachment; filename="all-music.m3u"';
            '';
          };

          "= /now-playing.json" = {
            root = nowPlayingDir;
            tryFiles = "/now-playing-default.json =404";

            extraConfig = ''
              add_header Cache-Control "no-store";
            '';
          };

          "= /recent.json" = {
            root = nowPlayingDir;
            tryFiles = "/recent-default.json =404";

            extraConfig = ''
              add_header Cache-Control "no-store";
            '';
          };

          "/covers/" = {
            root = nowPlayingDir;
            extraConfig = ''
              default_type image/jpeg;
              # The URL contains a content hash. Allow media sessions and car
              # stereos to cache artwork, but revalidate when that hash changes.
              add_header Cache-Control "no-cache" always;
              add_header Access-Control-Allow-Origin "*" always;
            '';
          };
        }
        // lib.concatMapAttrs (name: _: {
          "= /${name}.m3u" = {
            alias = "${stationPlaylists.${name}}";
            extraConfig = ''
              default_type audio/x-mpegurl;
              add_header Content-Disposition 'attachment; filename="${name}.m3u"';
            '';
          };

          "= /${name}/now-playing.json" = {
            root = nowPlayingDir;
            tryFiles = "/now-playing-${name}.json =404";

            extraConfig = ''
              add_header Cache-Control "no-store";
            '';
          };

          "= /${name}/recent.json" = {
            root = nowPlayingDir;
            tryFiles = "/recent-${name}.json =404";

            extraConfig = ''
              add_header Cache-Control "no-store";
            '';
          };

          "/${name}" = {
            proxyPass = "http://127.0.0.1:8000/${name}";
            extraConfig = icecastProxyConfig;
          };
        }) radioStations
        // {
          "/status.xsl" = {
            proxyPass = "http://127.0.0.1:8000/status.xsl";
            extraConfig = icecastProxyConfig;
          };

          # Preserve the legacy combined-stream URL for the visualizer
          # fallback and external players.
          "/stream" = {
            proxyPass = "http://127.0.0.1:8000/stream";
            extraConfig = icecastProxyConfig;
          };
        };
      };
    };
  };
}
