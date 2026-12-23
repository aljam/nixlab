{
  config,
  lib,
  mkSecret,
  ...
}:
let
  cfg = config.modules.features.searxng;
  port = 8099;

  # Cloudflare's published edge ranges (https://www.cloudflare.com/ips-v4 and
  # /ips-v6, fetched 2026-12-16). Update if Cloudflare changes them.
  cloudflareRanges = [
    "173.245.48.0/20"
    "103.21.244.0/22"
    "103.22.200.0/22"
    "103.31.4.0/22"
    "141.101.64.0/18"
    "108.162.192.0/18"
    "190.93.240.0/20"
    "188.114.96.0/20"
    "197.234.240.0/22"
    "198.41.128.0/17"
    "162.158.0.0/15"
    "104.16.0.0/13"
    "104.24.0.0/14"
    "172.64.0.0/13"
    "131.0.72.0/22"
    "2400:cb00::/32"
    "2606:4700::/32"
    "2803:f800::/32"
    "2405:b500::/32"
    "2405:8100::/32"
    "2a06:98c0::/29"
    "2c0f:f248::/32"
  ];
in
{
  options.modules.features.searxng.enable = lib.mkEnableOption "public SearXNG metasearch";

  config = lib.mkIf cfg.enable {
    # The secret holds only the raw random key; the template below turns it
    # into the environment file searx-init reads.
    sops.secrets."searxng-secret-key" = mkSecret {
      name = "searxng-secret-key";
      sopsFile = ../../secrets/media.yaml;
      owner = "searx";
      group = "searx";
      restartUnits = [
        "searx-init.service"
        "uwsgi.service"
      ];
    };

    sops.templates."searxng.env" = {
      owner = "searx";
      group = "searx";
      mode = "0400";
      restartUnits = [
        "searx-init.service"
        "uwsgi.service"
      ];
      content = ''
        SEARXNG_SECRET_KEY=${config.sops.placeholder."searxng-secret-key"}
      '';
    };

    services.searx = {
      enable = true;
      # uWSGI is recommended for public instances; the built-in server logs queries.
      configureUwsgi = true;
      uwsgiConfig.http = "127.0.0.1:${toString port}";
      # redisCreateLocally runs its own redis-searx on a Unix socket only
      # (port 0), so it does not touch PeerTube's Redis on 127.0.0.1:6379.
      redisCreateLocally = true;
      environmentFile = config.sops.templates."searxng.env".path;
      settings = {
        use_default_settings = true;
        server = {
          base_url = "https://search.${config.networking.myDomain}/";
          secret_key = "$SEARXNG_SECRET_KEY";
          limiter = true;
          public_instance = true;
        };
        search.formats = [ "html" ];
      };
      # The limiter walks X-Forwarded-For from the right and skips trusted
      # proxies: nginx (loopback), pfSense HAProxy, and the Cloudflare edge
      # that HAProxy appends with forwardfor.
      limiterSettings.botdetection.trusted_proxies = [
        "127.0.0.0/8"
        "::1"
        "${config.networking.fleet.proxy.ip}/32"
      ]
      ++ cloudflareRanges;
    };

    # Served on nginx port 80 next to stickers.derezzed.info, which HAProxy
    # already reaches (proxyBackendPorts already lists 80).
    # nginx adds the recommended proxy headers: X-Forwarded-For gets the
    # HAProxy address appended, X-Forwarded-Proto is http.
    # Keep Cookie forwarding: SearXNG stores preferences in cookies. The
    # oauth2-proxy cookie is Domain=derezzed.info and HttpOnly, so this public
    # vhost cannot read it from JavaScript.
    services.nginx.virtualHosts."search.${config.networking.myDomain}".locations."/".proxyPass =
      "http://127.0.0.1:${toString port}";
  };
}
