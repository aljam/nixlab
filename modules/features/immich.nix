{
  config,
  lib,
  ...
}:
let
  cfg = config.modules.features.immich;
  port = 2283;
  mediaLocation = "/mnt/media/immich";
in
{
  options.modules.features.immich.enable = lib.mkEnableOption "Immich photo and video library";

  config = lib.mkIf cfg.enable {
    services.immich = {
      enable = true;
      host = "127.0.0.1";
      inherit port mediaLocation;
      settings.server.externalDomain = "https://photos.${config.networking.myDomain}";
      # database.enable and redis.enable keep their defaults: a local
      # PostgreSQL created by the module (r730xd runs none; PeerTube and
      # Matrix use r820's), and its own redis-immich on a Unix socket only
      # (port 0), so PeerTube's Redis on 127.0.0.1:6379 is untouched.
    };

    # /mnt/media is the mediapool/media dataset that Sanoid snapshots. The
    # module only fixes ownership of a non-default mediaLocation, so create it.
    # 0700 keeps photos private to immich, unlike the shared media group dirs.
    systemd.tmpfiles.rules = [ "d ${mediaLocation} 0700 immich immich -" ];

    # Served on nginx port 80 next to search.derezzed.info, which HAProxy
    # already reaches (proxyBackendPorts already lists 80).
    services.nginx.virtualHosts."photos.${config.networking.myDomain}".locations."/" = {
      proxyPass = "http://127.0.0.1:${toString port}";
      proxyWebsockets = true;
      extraConfig = ''
        client_max_body_size 50000M;
        proxy_read_timeout 600s;
        proxy_send_timeout 600s;
      '';
    };
  };
}
