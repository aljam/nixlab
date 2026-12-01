{
  lib,
  config,
  pkgs,
  ...
}:
let
  cfg = config.modules.features.radio-visualizer;
  icecastMount = "/stream";
  visualizerHtml = builtins.readFile ./radio-visualizer.html;
  visualizerRoot = pkgs.writeTextDir "index.html" visualizerHtml;
  # Single-entry playlist so music apps and players can open the public stream.
  playlistFile = pkgs.writeText "radio.m3u" ''
    https://radio.${config.networking.myDomain}${icecastMount}
  '';
  listenAddress = config.networking.servicesBindAddress;
  nowPlayingDir = "/run/radio";
in
{
  options.modules.features.radio-visualizer.enable =
    lib.mkEnableOption "Butterchurn visualizer for the Icecast radio";

  config = lib.mkIf cfg.enable {
    # The pfSense HAProxy gateway terminates public TLS and forwards to this
    # LAN-only backend. Do not enable direct HTTP/HTTPS ingress here.
    networking.proxyBackendPorts = [ 8090 ];

    services.nginx = {
      enable = true;
      virtualHosts."radio-backend" = {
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

        locations."= /" = {
          root = visualizerRoot;
          tryFiles = "/index.html =404";
        };

        locations."= /index.html" = {
          root = visualizerRoot;
        };

        locations."= /radio.m3u" = {
          alias = "${playlistFile}";
          extraConfig = ''
            default_type audio/x-mpegurl;
            add_header Content-Disposition 'attachment; filename="derezzed-radio.m3u"';
          '';
        };

        locations."= /now-playing.json" = {
          root = nowPlayingDir;
          tryFiles = "/now-playing.json =404";

          extraConfig = ''
            add_header Cache-Control "no-store";
          '';
        };

        locations."= /recent.json" = {
          root = nowPlayingDir;
          tryFiles = "/recent.json =404";

          extraConfig = ''
            add_header Cache-Control "no-store";
          '';
        };

        locations.${icecastMount} = {
          proxyPass = "http://127.0.0.1:8000${icecastMount}";
          extraConfig = ''
            proxy_set_header Host $host;
            proxy_buffering off;
            proxy_cache off;
            proxy_read_timeout 3600s;
          '';
        };

        locations."/status.xsl" = {
          proxyPass = "http://127.0.0.1:8000/status.xsl";
        };
      };
    };
  };
}
