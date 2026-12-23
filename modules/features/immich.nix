{
  config,
  lib,
  mkSecret,
  ssoSecretsFile,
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
    # The same key that Kanidm reads on r820 as kanidm-immich-client-secret.
    sops.secrets."immich-oidc-client-secret" = mkSecret {
      name = "immich-oidc-client-secret";
      sopsFile = ssoSecretsFile;
      owner = "immich";
      group = "immich";
      restartUnits = [ "immich-server.service" ];
    };

    # ProtectSystem=strict from the shared baseline hides /mnt unless the
    # media directory is listed. Machine learning writes CacheDirectory.
    roles.security.systemdHardenedServices = [
      "immich-server"
      "immich-machine-learning"
    ];

    systemd.services.immich-server.serviceConfig.ReadWritePaths = [ mediaLocation ];

    services.immich = {
      enable = true;
      host = "127.0.0.1";
      inherit port mediaLocation;
      settings.server.externalDomain = "https://photos.${config.networking.myDomain}";
      settings.oauth = {
        enabled = true;
        issuerUrl = "https://auth.${config.networking.myDomain}/oauth2/openid/immich";
        clientId = "immich";
        clientSecret._secret = config.sops.secrets."immich-oidc-client-secret".path;
        buttonText = "Login with Kanidm";
        autoRegister = true;
        # Kanidm signs ID tokens with ES256; Immich defaults to RS256.
        signingAlgorithm = "ES256";
        # Kanidm rejects custom schemes, so mobile logins return through
        # Immich's own https redirect.
        mobileOverrideEnabled = true;
        mobileRedirectUri = "https://photos.${config.networking.myDomain}/api/oauth/mobile-redirect";
      };
      # Kanidm OIDC is the public login. Password login stays off now that the
      # first admin is bootstrapped. Confirm Immich mobile OIDC before merge.
      settings.passwordLogin.enabled = false;
      # Built-in daily database dumps (Immich defaults: 02:00, keep 14) land in
      # ${mediaLocation}/backups, so restic backs up a consistent dump.
      settings.backup.database = {
        enabled = true;
        keepLastAmount = 14;
      };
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
