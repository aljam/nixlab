{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.features.autobrr;
in
{
  options.modules.features.autobrr.enable = lib.mkEnableOption "Autobrr release automation";

  config = lib.mkIf cfg.enable {
    networking.proxyBackendPorts = [ 7474 ];

    users.groups.autobrr = { };
    users.users.autobrr = {
      isSystemUser = true;
      group = "autobrr";
    };

    roles.security.systemdHardenedServices = [ "autobrr" ];

    services.autobrr = {
      enable = true;
      openFirewall = false;
      # Reached only through the Kanidm forward-auth nginx (sso-forward-auth.nix).
      settings = {
        host = "127.0.0.1";
        # Forward authentication: trust the username nginx passes on, only from nginx.
        # authTrustedUser must equal the Kanidm preferred_username oauth2-proxy sends.
        # That claim is the SPN (aljam@auth.<domain>), matching Paperless Remote-User.
        authTrustedUserHeader = "X-Forwarded-User";
        authTrustedUser = "aljam@auth.${config.networking.myDomain}";
        authAllowedPeerCIDRs = [ "127.0.0.1/32" ];
        corsAllowedOrigins = "https://autobrr.${config.networking.myDomain}";
      };
    };

    systemd.services.autobrr.serviceConfig = {
      ReadWritePaths = [ "/var/lib/autobrr" ];
    };

    assertions = [
      # Autobrr should use the host's service address rather than every interface.
      {
        assertion =
          !(config.services.autobrr.enable or false) || config.services.autobrr.settings.host != "0.0.0.0";
        message = "Autobrr must not bind to all interfaces.";
      }
    ];
  };
}
