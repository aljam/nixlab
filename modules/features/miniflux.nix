# Miniflux RSS reader on r730xd.
#
# Kanidm has no Miniflux OIDC client in this flake, and adding one would
# change r820. The public hostname sits behind sso-forward-auth.nix, which
# passes the Kanidm SPN (aljam@auth.<domain>) as Remote-User. Miniflux
# listens on loopback only, so HAProxy and the LAN cannot skip that gate.
# Port 8080 is qBittorrent; 8085 is unused.
{
  config,
  lib,
  mkSecret,
  ...
}:
let
  cfg = config.modules.features.miniflux;
  port = 8085;
in
{
  options.modules.features.miniflux.enable = lib.mkEnableOption "Miniflux RSS reader";

  config = lib.mkIf cfg.enable {
    # DynamicUser would leave no static owner for the SOPS template.
    users.groups.miniflux = { };
    users.users.miniflux = {
      isSystemUser = true;
      group = "miniflux";
    };

    sops.secrets."miniflux-admin-password" = mkSecret {
      name = "miniflux-admin-password";
      sopsFile = ../../secrets/media.yaml;
      owner = "miniflux";
      group = "miniflux";
      restartUnits = [ "miniflux.service" ];
    };

    # Keep ADMIN_PASSWORD out of the Nix store. CREATE_ADMIN reads this
    # EnvironmentFile on first start only. The username is the Kanidm SPN
    # that sso-forward-auth.nix copies into Remote-User.
    sops.templates."miniflux.env" = {
      owner = "miniflux";
      group = "miniflux";
      mode = "0400";
      restartUnits = [ "miniflux.service" ];
      content = ''
        ADMIN_USERNAME=aljam@auth.${config.networking.myDomain}
        ADMIN_PASSWORD=${config.sops.placeholder."miniflux-admin-password"}
      '';
    };

    services.miniflux = {
      enable = true;
      createDatabaseLocally = true;
      adminCredentialsFile = config.sops.templates."miniflux.env".path;
      config = {
        LISTEN_ADDR = "127.0.0.1:${toString port}";
        BASE_URL = "https://miniflux.${config.networking.myDomain}/";
        TRUSTED_REVERSE_PROXY_NETWORKS = "127.0.0.1/32";
        # sso-forward-auth.nix overwrites Remote-User from oauth2-proxy.
        AUTH_PROXY_HEADER = "Remote-User";
        AUTH_PROXY_USER_CREATION = "1";
      };
    };

    roles.security.systemdHardenedServices = [ "miniflux" ];

    systemd.services.miniflux.serviceConfig = {
      DynamicUser = lib.mkForce false;
      User = "miniflux";
      Group = "miniflux";
    };

    assertions = [
      {
        assertion = config.services.miniflux.config.LISTEN_ADDR == "127.0.0.1:${toString port}";
        message = "Miniflux must listen on loopback so only the Kanidm forward-auth nginx can reach it.";
      }
      {
        assertion = config.modules.features.sso-forward-auth.enable or false;
        message = "modules.features.miniflux requires modules.features.sso-forward-auth.";
      }
      {
        assertion = (config.modules.features.sso-forward-auth.upstreams.miniflux or null) == port;
        message = "modules.features.sso-forward-auth.upstreams.miniflux must be ${toString port}.";
      }
    ];
  };
}
