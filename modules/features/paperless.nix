# Paperless-ngx document archive on r730xd.
#
# Kanidm has no Paperless OIDC client in this flake, and adding one would
# change r820. The public hostname sits behind sso-forward-auth.nix, which
# passes the Kanidm SPN (aljam@auth.<domain>) as Remote-User. Paperless
# listens on loopback only, so that header cannot arrive from HAProxy or
# the LAN.
{
  config,
  lib,
  mkSecret,
  ...
}:
let
  cfg = config.modules.features.paperless;
  port = 28981;
  dataDir = "/mnt/media/paperless";
  paperlessUnits = [
    "paperless-consumer.service"
    "paperless-scheduler.service"
    "paperless-task-queue.service"
    "paperless-web.service"
  ];
in
{
  options.modules.features.paperless.enable = lib.mkEnableOption "Paperless-ngx document archive";

  config = lib.mkIf cfg.enable {
    sops.secrets."paperless-admin-password" = mkSecret {
      name = "paperless-admin-password";
      sopsFile = ../../secrets/media.yaml;
      owner = "paperless";
      group = "paperless";
      restartUnits = [ "paperless-scheduler.service" ];
    };

    sops.secrets."paperless-secret-key" = mkSecret {
      name = "paperless-secret-key";
      sopsFile = ../../secrets/media.yaml;
      owner = "paperless";
      group = "paperless";
      restartUnits = paperlessUnits;
    };

    # Keep PAPERLESS_SECRET_KEY out of the Nix store.
    sops.templates."paperless.env" = {
      owner = "paperless";
      group = "paperless";
      mode = "0400";
      restartUnits = paperlessUnits;
      content = ''
        PAPERLESS_SECRET_KEY=${config.sops.placeholder."paperless-secret-key"}
      '';
    };

    # Upstream already sandboxes these units. The shared baseline adds
    # ProtectHome; the paperless home is dataDir, not /home.
    roles.security.systemdHardenedServices = [
      "paperless-web"
      "paperless-scheduler"
      "paperless-consumer"
      "paperless-task-queue"
    ];

    services.paperless = {
      enable = true;
      address = "127.0.0.1";
      inherit port dataDir;
      passwordFile = config.sops.secrets."paperless-admin-password".path;
      environmentFile = config.sops.templates."paperless.env".path;
      exporter.enable = true;
      settings = {
        PAPERLESS_URL = "https://paperless.${config.networking.myDomain}";
        PAPERLESS_OCR_LANGUAGE = "eng";
        # Trust only the local forward-auth nginx.
        PAPERLESS_TRUSTED_PROXIES = "127.0.0.1";
        PAPERLESS_USE_X_FORWARD_HOST = true;
        PAPERLESS_PROXY_SSL_HEADER = [
          "HTTP_X_FORWARDED_PROTO"
          "https"
        ];
        # sso-forward-auth.nix overwrites Remote-User from oauth2-proxy.
        PAPERLESS_ENABLE_HTTP_REMOTE_USER = true;
        PAPERLESS_ENABLE_HTTP_REMOTE_USER_API = true;
        # Kanidm SPN from Remote-User; manage_superuser makes this the passwordFile admin.
        PAPERLESS_ADMIN_USER = "aljam@auth.${config.networking.myDomain}";
      };
    };

    # /mnt/media is the mediapool/media dataset that Sanoid snapshots.
    # 0700 keeps documents private to paperless, unlike the shared media dirs.
    # consume and media must exist before pre-start; export holds exporter output.
    systemd.tmpfiles.rules = [
      "d ${config.services.paperless.dataDir} 0700 paperless paperless -"
      "d ${config.services.paperless.consumptionDir} 0700 paperless paperless -"
      "d ${config.services.paperless.mediaDir} 0700 paperless paperless -"
      "d ${config.services.paperless.exporter.directory} 0700 paperless paperless -"
    ];

    assertions = [
      {
        assertion = config.services.paperless.address == "127.0.0.1";
        message = "Paperless must listen on loopback so only the Kanidm forward-auth nginx can reach it.";
      }
      {
        assertion = config.modules.features.sso-forward-auth.enable or false;
        message = "modules.features.paperless requires modules.features.sso-forward-auth.";
      }
      {
        assertion = (config.modules.features.sso-forward-auth.upstreams.paperless or null) == port;
        message = "modules.features.sso-forward-auth.upstreams.paperless must be ${toString port}.";
      }
    ];
  };
}
