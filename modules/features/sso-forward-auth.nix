# Kanidm sign-in in front of web apps that cannot do OIDC themselves (the *arr
# apps and Homepage), docs/runbooks/sso.md.
#
# - pfSense HAProxy sends their hostnames to nginx on :8090 (backend
#   r730xd_sso). nginx asks oauth2-proxy (auth_request) whether the browser
#   has signed in to Kanidm as a member of arr_users, and sends everyone else
#   to the Kanidm login.
# - Every hostname signs in through the portal hostname (Homepage), so the
#   Kanidm client has one redirect URL. The cookie is set for the whole domain.
# - The apps keep their own login. /api stays open on the apps (not on the
#   portal), because it needs the app's API key anyway and phone apps and
#   Homepage widgets cannot follow a browser login.
{
  config,
  lib,
  mkSecret,
  ...
}:
let
  cfg = config.modules.features.sso-forward-auth;

  port = 8090;
  myDomain = config.networking.myDomain;
  fqdn = name: "${name}.${myDomain}";
  portal = fqdn cfg.portal;
  # Kanidm (kanidm.nix) sends group names as SPNs: group@auth.<domain>.
  kanidm = fqdn "auth";

  secret =
    name: sopsFile:
    mkSecret {
      inherit name sopsFile;
      owner = "oauth2-proxy";
      group = "oauth2-proxy";
      restartUnits = [ "oauth2-proxy.service" ];
    };
in
{
  options.modules.features.sso-forward-auth = {
    enable = lib.mkEnableOption "Kanidm forward auth (oauth2-proxy and nginx) for apps without OIDC";

    portal = lib.mkOption {
      type = lib.types.str;
      default = "home";
      description = "Host name (under networking.myDomain) that handles the sign-in. Must be in upstreams.";
    };

    upstreams = lib.mkOption {
      type = lib.types.attrsOf lib.types.port;
      example = {
        home = 8082;
        sonarr = 8989;
      };
      description = "Host name (under networking.myDomain) to protect, and the local port of its app.";
    };
  };

  config = lib.mkIf cfg.enable {
    sops.secrets = {
      # The same key that Kanidm reads on r820.
      oauth2-proxy-client-secret = secret "oauth2-proxy-client-secret" ../../secrets/monitoring.yaml;
      oauth2-proxy-cookie-secret = secret "oauth2-proxy-cookie-secret" ../../secrets/media.yaml;
    };

    services.oauth2-proxy = {
      enable = true;
      provider = "oidc";
      clientID = "oauth2_proxy";
      oidcIssuerUrl = "https://${kanidm}/oauth2/openid/oauth2_proxy";
      clientSecretFile = config.sops.secrets.oauth2-proxy-client-secret.path;
      cookie.secretFile = config.sops.secrets.oauth2-proxy-cookie-secret.path;
      cookie.domain = ".${myDomain}";
      scope = "openid profile email groups";
      email.domains = [ "*" ];
      # nginx sees plain HTTP from HAProxy, so the URL is not derived.
      redirectURL = "https://${portal}/oauth2/callback";
      reverseProxy = true;
      trustedProxyIP = [ "127.0.0.1" ];
      extraConfig = {
        # Kanidm enforces PKCE.
        code-challenge-method = "S256";
        # Allow returning to the protected hostnames after the sign-in.
        whitelist-domain = ".${myDomain}";
      };

      nginx = {
        domain = portal;
        virtualHosts = lib.mapAttrs' (
          name: _: lib.nameValuePair (fqdn name) { allowed_groups = [ "arr_users@${kanidm}" ]; }
        ) cfg.upstreams;
      };
    };

    services.nginx = {
      enable = true;
      virtualHosts = lib.mapAttrs' (
        name: upstreamPort:
        let
          proxyPass = "http://127.0.0.1:${toString upstreamPort}";
        in
        lib.nameValuePair (fqdn name) {
          listen = [
            {
              addr = config.networking.servicesBindAddress;
              inherit port;
            }
          ];
          locations = {
            "/" = {
              inherit proxyPass;
              proxyWebsockets = true;
            };
          }
          // lib.optionalAttrs (name != cfg.portal) {
            "/api" = {
              inherit proxyPass;
              extraConfig = "auth_request off;";
            };
          };
        }
      ) cfg.upstreams;
    };

    assertions = [
      # The nginx listener is shared with radio-visualizer.nix, which already
      # puts the port in the HAProxy allowlist (duplicates are refused).
      {
        assertion = lib.elem port config.networking.proxyBackendPorts;
        message = "sso-forward-auth needs port ${toString port} in networking.proxyBackendPorts.";
      }
      {
        assertion = cfg.upstreams ? ${cfg.portal};
        message = "modules.features.sso-forward-auth.upstreams must include the portal (${cfg.portal}).";
      }
    ];
  };
}
