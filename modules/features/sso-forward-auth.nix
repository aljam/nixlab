# Kanidm sign-in in front of web apps that cannot do OIDC themselves (the *arr
# apps, Homepage and Paperless), docs/runbooks/sso.md.
#
# - pfSense HAProxy sends their hostnames to nginx on :8090 (backend
#   r730xd_sso). nginx asks oauth2-proxy (auth_request) whether the browser
#   has signed in to Kanidm as a member of arr_users, and sends everyone else
#   to the Kanidm login.
# - Every hostname signs in through the portal hostname (Homepage), so the
#   Kanidm client has one redirect URL. The cookie is set for the whole domain.
# - The *arr apps and Bazarr behind it have their own login turned off, so
#   Kanidm is the only login on the public hostnames. Anyone who reaches the
#   apps' ports directly on the LAN skips every login. Homepage's password
#   gate is turned off in homepage.nix while it is behind forward auth.
# - /api on the apps in apiKeyApps accepts the app API key without a browser
#   login, because phone apps cannot follow Kanidm. nginx only checks that a
#   key is present; the app checks its value. A request with no API key still
#   has to pass the Kanidm check. autobrr has its own variant below. Every
#   other upstream stays fully behind Kanidm. Homepage in this repository only
#   links to the apps; it does not call their APIs.
{
  config,
  lib,
  mkSecrets,
  ssoSecretsFile,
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

  # nginx sees plain HTTP from HAProxy, so $scheme is http. Everything here is
  # only reached through the HTTPS frontend: tell oauth2-proxy and the apps
  # that the browser used https. These lines come before the ones the nginx
  # modules add (X-Scheme $scheme and the recommended headers with
  # X-Forwarded-Proto $scheme). nginx sends both, and Go reads the first.
  httpsHeaders = ''
    proxy_set_header X-Scheme https;
    proxy_set_header X-Forwarded-Proto https;
    proxy_set_header X-Auth-Request-Redirect https://$host$request_uri;
  '';
  httpsLocations = [
    "/oauth2/"
    "= /oauth2/auth"
  ];

  # Only list an app here if everything sensitive under its /api rejects a wrong key.
  # Cleanuparr does not qualify: /api/auth (first-run setup, login) is anonymous.
  apiKeyApps = [
    "sonarr"
    "radarr"
    "prowlarr"
    "lidarr"
    "bazarr"
  ];

  # Phone apps send the *arr API key. Everyone else still needs Kanidm.
  # nginx header variables are case-insensitive, so this matches X-Api-Key
  # and Bazarr's X-API-KEY.
  arrApiAuth = ''
    internal;
    if ($http_x_api_key != "") {
      return 204;
    }
    if ($arg_apikey != "") {
      return 204;
    }
    proxy_pass http://127.0.0.1:4180/oauth2/auth?allowed_groups=arr_users%40${kanidm};
    proxy_pass_request_body off;
    proxy_set_header Content-Length "";
    proxy_set_header X-Scheme https;
    proxy_set_header X-Forwarded-Proto https;
  '';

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
    # The apps' own sign-in is off, so HAProxy must not reach them directly.
    networking.ssoProtectedPorts = lib.attrValues cfg.upstreams;

    # HAProxy reaches the forward-auth nginx on this port (backend r730xd_sso).
    # Radio visualizer shares the listener; this module owns the allow-list entry.
    networking.proxyBackendPorts = [ port ];

    sops.secrets =
      mkSecrets
        {
          sopsFile = ssoSecretsFile;
          owner = "oauth2-proxy";
          group = "oauth2-proxy";
          restartUnits = [ "oauth2-proxy.service" ];
        }
        {
          # The same key that Kanidm reads on r820.
          oauth2-proxy-client-secret = { };
          oauth2-proxy-cookie-secret.sopsFile = ../../secrets/media.yaml;
        };

    # Servarr reads SONARR__AUTH__METHOD and friends; env vars win over config.xml.
    services.sonarr.settings.auth.method = lib.mkIf (cfg.upstreams ? sonarr) "External";
    services.radarr.settings.auth.method = lib.mkIf (cfg.upstreams ? radarr) "External";
    services.prowlarr.settings.auth.method = lib.mkIf (cfg.upstreams ? prowlarr) "External";
    services.lidarr.settings.auth.method = lib.mkIf (cfg.upstreams ? lidarr) "External";
    # Bazarr reads DYNACONF_AUTH__TYPE; null is its "no authentication".
    services.bazarr.settings.auth.type = lib.mkIf (cfg.upstreams ? bazarr) null;

    # With the apps' own login off, only nginx on this host may reach them. The
    # firewall already keeps the LAN out; listening on loopback keeps them
    # closed even if a firewall rule is ever wrong.
    services.sonarr.settings.server.bindaddress = lib.mkIf (cfg.upstreams ? sonarr) "127.0.0.1";
    services.radarr.settings.server.bindaddress = lib.mkIf (cfg.upstreams ? radarr) "127.0.0.1";
    services.prowlarr.settings.server.bindaddress = lib.mkIf (cfg.upstreams ? prowlarr) "127.0.0.1";
    services.lidarr.settings.server.bindaddress = lib.mkIf (cfg.upstreams ? lidarr) "127.0.0.1";
    services.bazarr.settings.general.ip = lib.mkIf (cfg.upstreams ? bazarr) "127.0.0.1";
    # Homepage's Next.js server reads HOSTNAME as its listen address.
    systemd.services.homepage-dashboard =
      lib.mkIf (config.services.homepage-dashboard.enable && cfg.upstreams ? home)
        {
          environment.HOSTNAME = "127.0.0.1";
        };

    services.oauth2-proxy = {
      enable = true;
      # Return X-Auth-Request-* headers from /oauth2/auth, so nginx can pass the username on.
      setXauthrequest = true;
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

    roles.security.systemdHardenedServices = [ "oauth2-proxy" ];
    systemd.services.oauth2-proxy.serviceConfig.RestrictAddressFamilies = [
      "AF_UNIX"
      "AF_INET"
      "AF_INET6"
    ];

    services.nginx = {
      enable = true;
      # Newer gixy flags every location here that sets its own proxy_set_header
      # (the oauth2 and auth-subrequest locations), because nginx then drops the
      # headers set at http level (Host, X-Forwarded-For, ...). Those locations
      # only talk to oauth2-proxy on loopback, so skip just this lint.
      # Setting checkConfig.skips replaces the nixpkgs default list instead of
      # extending it, so the four defaults are repeated here.
      checkConfig.skips = [
        "default_server_flag"
        "try_files_is_evil_too"
        "proxy_buffering_off"
        "ssl_ecdh_curve"
        "proxy_set_header_redefinition"
      ];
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
          locations =
            lib.genAttrs httpsLocations (_: {
              extraConfig = httpsHeaders;
            })
            // {
              "/" = {
                inherit proxyPass;
                proxyWebsockets = true;
                extraConfig =
                  httpsHeaders
                  # Pass the Kanidm username to autobrr's forward authentication. Setting the
                  # header replaces any copy the client sent.
                  + lib.optionalString (name == "autobrr") ''
                    auth_request_set $preferred_username $upstream_http_x_auth_request_preferred_username;
                    proxy_set_header X-Forwarded-User $preferred_username;
                  ''
                  # Paperless, Linkding, and Miniflux HTTP remote-user login.
                  # Overwrite Remote-User so a client cannot authenticate by
                  # sending the header itself.
                  + lib.optionalString (name == "paperless" || name == "bookmarks" || name == "miniflux") ''
                    auth_request_set $preferred_username $upstream_http_x_auth_request_preferred_username;
                    proxy_set_header Remote-User $preferred_username;
                  '';
              };
              # The module sends people to sign in with rd=$scheme://...; use https.
              "@redirectToAuth2ProxyLogin".return =
                lib.mkForce "307 https://${portal}/oauth2/start?rd=https://$host$request_uri";
            }
            // lib.optionalAttrs (lib.elem name apiKeyApps) {
              "/api" = {
                inherit proxyPass;
                extraConfig = ''
                  auth_request /arr-api-auth;
                ''
                + httpsHeaders;
              };
              "= /arr-api-auth" = {
                extraConfig = arrApiAuth;
              };
            }
            // lib.optionalAttrs (name == "autobrr") {
              # autobrr's own API lives under /api and needs the username too, so unlike the
              # other apps /api stays behind Kanidm. Requests with an autobrr API key skip
              # sign-in instead (autobrr checks the key itself).
              "/api" = {
                inherit proxyPass;
                extraConfig = ''
                  auth_request /autobrr-api-auth;
                ''
                + httpsHeaders
                + ''
                  auth_request_set $preferred_username $upstream_http_x_auth_request_preferred_username;
                  proxy_set_header X-Forwarded-User $preferred_username;
                '';
              };
              "= /autobrr-api-auth" = {
                extraConfig = ''
                  internal;
                  if ($http_x_api_token != "") {
                    return 204;
                  }
                  if ($arg_apikey != "") {
                    return 204;
                  }
                  proxy_pass http://127.0.0.1:4180/oauth2/auth?allowed_groups=arr_users%40${kanidm};
                  proxy_pass_request_body off;
                  proxy_set_header Content-Length "";
                  proxy_set_header X-Scheme https;
                  proxy_set_header X-Forwarded-Proto https;
                '';
              };
            };
          # oauth2-proxy's callback sets large cookies (ID and refresh tokens),
          # which overflow nginx's default 4k/8k proxy buffers (502).
          extraConfig = ''
            proxy_buffer_size 16k;
            proxy_buffers 8 16k;
            proxy_busy_buffers_size 32k;
          ''
          + lib.optionalString (name == "paperless") ''
            client_max_body_size 500M;
            proxy_read_timeout 600s;
            proxy_send_timeout 600s;
          '';
        }
      ) cfg.upstreams;
    };

    assertions = [
      {
        assertion = cfg.upstreams ? ${cfg.portal};
        message = "modules.features.sso-forward-auth.upstreams must include the portal (${cfg.portal}).";
      }
    ]
    ++ lib.optional (cfg.upstreams ? sonarr) {
      assertion = (config.services.sonarr.settings.server.bindaddress or "") == "127.0.0.1";
      message = "Sonarr must listen on loopback so only the Kanidm forward-auth nginx can reach it.";
    }
    ++ lib.optional (cfg.upstreams ? radarr) {
      assertion = (config.services.radarr.settings.server.bindaddress or "") == "127.0.0.1";
      message = "Radarr must listen on loopback so only the Kanidm forward-auth nginx can reach it.";
    }
    ++ lib.optional (cfg.upstreams ? prowlarr) {
      assertion = (config.services.prowlarr.settings.server.bindaddress or "") == "127.0.0.1";
      message = "Prowlarr must listen on loopback so only the Kanidm forward-auth nginx can reach it.";
    }
    ++ lib.optional (cfg.upstreams ? lidarr) {
      assertion = (config.services.lidarr.settings.server.bindaddress or "") == "127.0.0.1";
      message = "Lidarr must listen on loopback so only the Kanidm forward-auth nginx can reach it.";
    }
    ++ lib.optional (cfg.upstreams ? bazarr) {
      assertion = (config.services.bazarr.settings.general.ip or "") == "127.0.0.1";
      message = "Bazarr must listen on loopback so only the Kanidm forward-auth nginx can reach it.";
    }
    ++ lib.optional (cfg.upstreams ? home && config.services.homepage-dashboard.enable) {
      assertion = (config.systemd.services.homepage-dashboard.environment.HOSTNAME or "") == "127.0.0.1";
      message = "Homepage must listen on loopback so only the Kanidm forward-auth nginx can reach it.";
    };
  };
}
