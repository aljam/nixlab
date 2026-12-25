# Uptime Kuma status dashboard on r730xd.
#
# Monitoring/admin UI, same exposure model as Homepage: the module lists
# the app port in proxyBackendPorts, sso-forward-auth puts it on
# ssoProtectedPorts, and the process listens on loopback so HAProxy
# reaches it only through the Kanidm nginx on 8090.
{
  config,
  lib,
  ...
}:
let
  cfg = config.modules.features.uptime-kuma;
  port = 3001;
in
{
  options.modules.features.uptime-kuma.enable = lib.mkEnableOption "Uptime Kuma status dashboard";

  config = lib.mkIf cfg.enable {
    networking.proxyBackendPorts = [ port ];

    services.uptime-kuma = {
      enable = true;
      settings = {
        HOST = "127.0.0.1";
        PORT = toString port;
      };
    };

    assertions = [
      {
        assertion = config.services.uptime-kuma.settings.HOST == "127.0.0.1";
        message = "Uptime Kuma must listen on loopback so only the Kanidm forward-auth nginx can reach it.";
      }
      {
        assertion = config.modules.features.sso-forward-auth.enable or false;
        message = "modules.features.uptime-kuma requires modules.features.sso-forward-auth.";
      }
      {
        assertion = (config.modules.features.sso-forward-auth.upstreams.status or null) == port;
        message = "modules.features.sso-forward-auth.upstreams.status must be ${toString port}.";
      }
    ];
  };
}
