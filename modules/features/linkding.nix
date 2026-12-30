# Linkding bookmark manager on r730xd.
#
# Kanidm has no Linkding OIDC client in this flake, and adding one would
# change r820. The public hostname sits behind sso-forward-auth.nix.
# Linkding listens on loopback only, so HAProxy and the LAN cannot skip
# that gate. Default port 9090 is Prometheus; 9091 is unused.
# LD_ENABLE_AUTH_PROXY trusts Remote-User from the forward-auth nginx,
# so no SOPS password is required and activation does not wait on a
# secret file. The first Kanidm visit creates the local Linkding user.
{
  config,
  lib,
  ...
}:
let
  cfg = config.modules.features.linkding;
  port = 9091;
  hostname = "bookmarks.${config.networking.myDomain}";
in
{
  options.modules.features.linkding.enable = lib.mkEnableOption "Linkding bookmark manager";

  config = lib.mkIf cfg.enable {
    # linkding-setup and linkding-background-tasks share this unit's state.
    roles.security.systemdHardenedServices = [
      "linkding"
      "linkding-setup"
      "linkding-background-tasks"
    ];

    services.linkding = {
      enable = true;
      address = "127.0.0.1";
      inherit port;
      settings = {
        HOST_NAME = hostname;
        LD_ENABLE_AUTH_PROXY = "True";
        # Django exposes the Remote-User request header as HTTP_REMOTE_USER.
        LD_AUTH_PROXY_USERNAME_HEADER = "HTTP_REMOTE_USER";
        LD_AUTH_PROXY_LOGOUT_URL = "https://${hostname}/oauth2/sign_out";
        LD_CSRF_TRUSTED_ORIGINS = "https://${hostname}";
      };
    };

    assertions = [
      {
        assertion = config.services.linkding.address == "127.0.0.1";
        message = "Linkding must listen on loopback so only the Kanidm forward-auth nginx can reach it.";
      }
      {
        assertion = config.modules.features.sso-forward-auth.enable or false;
        message = "modules.features.linkding requires modules.features.sso-forward-auth.";
      }
      {
        assertion = (config.modules.features.sso-forward-auth.upstreams.bookmarks or null) == port;
        message = "modules.features.sso-forward-auth.upstreams.bookmarks must be ${toString port}.";
      }
    ];
  };
}
