# Kanidm: the single sign-on (OIDC) provider for the homelab, on r820.
#
# - https://auth.<domain> through the pfSense HAProxy, like the other web
#   services. Kanidm only serves HTTPS, even behind a proxy, so HAProxy talks
#   TLS to it. The backend certificate is self-signed (kanidm-tls-cert below)
#   and HAProxy does not verify it; browsers only ever see HAProxy's
#   certificate.
# - Everything is declared here and applied by the upstream provisioning tool
#   on every start: the admin passwords, the groups, the person and the OAuth2
#   clients with their secrets. Passwords of people are not; set those with a
#   reset token (docs/runbooks/sso.md).
# - Clients: Grafana (r730xd), Forgejo (this host), oauth2-proxy in front of
#   the *arr apps and Homepage (r730xd, sso-forward-auth.nix), and Jellyfin
#   for the SSO plugin, which is configured in the Jellyfin UI.
# - A nightly online backup gives restic a consistent copy of the database; the
#   restic job itself is declared in the host configuration.
{
  lib,
  config,
  pkgs,
  mkSecrets,
  ssoSecretsFile,
  ...
}:
let
  cfg = config.modules.features.kanidm;

  port = 8443;
  address = config.networking.servicesBindAddress;
  myDomain = config.networking.myDomain;
  domain = "auth.${myDomain}";
  tlsDir = "/var/lib/kanidm-tls";

  secretPath = name: config.sops.secrets.${name}.path;
in
{
  options.modules.features.kanidm = {
    enable = lib.mkEnableOption "Kanidm single sign-on (OIDC provider)";

    personMail = lib.mkOption {
      type = lib.types.str;
      default = "aljam@${myDomain}";
      description = "Mail address of the aljam person. Grafana requires one; nothing is ever mailed to it.";
    };
  };

  config = lib.mkIf cfg.enable {
    networking.proxyBackendPorts = [ port ];

    sops.secrets =
      mkSecrets
        {
          sopsFile = ../../secrets/kanidm.yaml;
          owner = "kanidm";
          group = "kanidm";
          restartUnits = [ "kanidm.service" ];
        }
        {
          kanidm-admin-password = { };
          kanidm-idm-admin-password = { };
          kanidm-jellyfin-client-secret = { };
          # Forgejo reads the same key (forgejo.nix).
          kanidm-forgejo-client-secret = { };
          # The same key that Grafana reads on r730xd.
          kanidm-grafana-client-secret = {
            sopsFile = ssoSecretsFile;
            key = "grafana-oidc-client-secret";
          };
          # The same key that oauth2-proxy reads on r730xd.
          kanidm-oauth2-proxy-client-secret = {
            sopsFile = ssoSecretsFile;
            key = "oauth2-proxy-client-secret";
          };
          # The same key that Immich reads on r730xd.
          kanidm-immich-client-secret = {
            sopsFile = ssoSecretsFile;
            key = "immich-oidc-client-secret";
          };
        };

    services.kanidm = {
      package = pkgs.kanidmWithSecretProvisioning_1_12;
      server.enable = true;

      server.settings = {
        inherit domain;
        origin = "https://${domain}";
        bindaddress = "${address}:${toString port}";
        tls_chain = "${tlsDir}/chain.pem";
        tls_key = "${tlsDir}/key.pem";
        # Log the real client address that HAProxy passes on.
        http_client_address_info.x-forward-for = [ config.networking.fleet.proxy.ip ];
        # Daily at 06:00 UTC (01:00 or 02:00 in Toronto), before the restic job.
        online_backup = {
          schedule = "00 06 * * *";
          versions = 7;
        };
      };

      provision = {
        enable = true;
        # The listener is on the LAN address only, with a self-signed certificate.
        instanceUrl = "https://${address}:${toString port}";
        acceptInvalidCerts = true;
        adminPasswordFile = secretPath "kanidm-admin-password";
        idmAdminPasswordFile = secretPath "kanidm-idm-admin-password";

        groups = {
          grafana_users = { };
          grafana_admins = { };
          jellyfin_users = { };
          jellyfin_admins = { };
          forgejo_users = { };
          # Signs in to everything behind oauth2-proxy (sso-forward-auth.nix).
          arr_users = { };
        };

        persons.aljam = {
          displayName = "Aljam";
          mailAddresses = [ cfg.personMail ];
          groups = [
            "grafana_users"
            "grafana_admins"
            "jellyfin_users"
            "jellyfin_admins"
            "forgejo_users"
            "arr_users"
          ];
        };

        systems.oauth2 = {
          grafana = {
            displayName = "Grafana";
            originUrl = "https://grafana.${myDomain}/login/generic_oauth";
            originLanding = "https://grafana.${myDomain}/login/generic_oauth";
            basicSecretFile = secretPath "kanidm-grafana-client-secret";
            scopeMaps.grafana_users = [
              "openid"
              "profile"
              "email"
              "groups"
            ];
            claimMaps.grafana_role = {
              joinType = "array";
              valuesByGroup.grafana_admins = [ "Admin" ];
            };
          };

          # Redirect URLs of a jellyfin-plugin-sso provider named "kanidm".
          jellyfin = {
            displayName = "Jellyfin";
            originUrl = [
              "https://jellyfin.${myDomain}/sso/OID/redirect/kanidm"
              "https://jellyfin.${myDomain}/sso/OID/r/kanidm"
            ];
            originLanding = "https://jellyfin.${myDomain}/";
            basicSecretFile = secretPath "kanidm-jellyfin-client-secret";
            preferShortUsername = true;
            scopeMaps.jellyfin_users = [
              "openid"
              "profile"
              "groups"
            ];
          };

          # Login source "kanidm", added by forgejo-bootstrap.
          forgejo = {
            displayName = "Forgejo";
            originUrl = "https://git.${myDomain}/user/oauth2/kanidm/callback";
            originLanding = "https://git.${myDomain}/";
            basicSecretFile = secretPath "kanidm-forgejo-client-secret";
            # Forgejo user names cannot contain "@".
            preferShortUsername = true;
            scopeMaps.forgejo_users = [
              "openid"
              "profile"
              "email"
            ];
          };

          # oauth2-proxy on r730xd. Every protected hostname signs in through
          # the Homepage hostname, so there is one redirect URL.
          oauth2_proxy = {
            displayName = "Media apps";
            originUrl = "https://home.${myDomain}/oauth2/callback";
            originLanding = "https://home.${myDomain}/";
            basicSecretFile = secretPath "kanidm-oauth2-proxy-client-secret";
            scopeMaps.arr_users = [
              "openid"
              "profile"
              "email"
              "groups"
            ];
          };

          # Native OIDC login in Immich on r730xd (immich.nix), not the
          # forward-auth gate, which would break the mobile app.
          immich = {
            displayName = "Immich";
            originUrl = [
              "https://photos.${myDomain}/auth/login"
              "https://photos.${myDomain}/user-settings"
              "https://photos.${myDomain}/api/oauth/mobile-redirect"
            ];
            originLanding = "https://photos.${myDomain}/";
            basicSecretFile = secretPath "kanidm-immich-client-secret";
            scopeMaps.arr_users = [
              "openid"
              "profile"
              "email"
              "groups"
            ];
          };
        };
      };
    };

    # On a brand-new database the provisioning step (ExecStartPost) cannot set
    # the client secrets yet: the patch that allows it only takes effect from
    # the second start. Restarting on failure makes the first deploy converge
    # on its own.
    # Keep Kanidm on the nixpkgs profile. That unit leaves ProtectSystem unset
    # and force-disables PrivateUsers so it can bind and read its secrets.
    systemd.services.kanidm.serviceConfig = {
      Restart = "on-failure";
      RestartSec = "10s";
    };

    # Self-signed certificate for the HAProxy-to-Kanidm hop. It is created
    # once, never replaced, and valid for ten years: HAProxy does not verify
    # it. Root owns it so Kanidm can read but not change it.
    systemd.services.kanidm-tls-cert = {
      description = "Create the Kanidm backend TLS certificate if absent";
      before = [ "kanidm.service" ];
      requiredBy = [ "kanidm.service" ];
      serviceConfig = {
        Type = "oneshot";
        UMask = "0077";
      };
      script = ''
        install -d -m 0750 -o root -g kanidm ${tlsDir}
        if [ -s ${tlsDir}/key.pem ] && [ -s ${tlsDir}/chain.pem ]; then
          exit 0
        fi

        ${lib.getExe pkgs.openssl} req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 \
          -nodes -days 3650 -subj "/CN=${domain}" \
          -addext "subjectAltName=DNS:${domain},IP:${address}" \
          -addext "basicConstraints=critical,CA:FALSE" \
          -addext "keyUsage=critical,digitalSignature" \
          -addext "extendedKeyUsage=serverAuth" \
          -keyout ${tlsDir}/key.pem.new -out ${tlsDir}/chain.pem.new

        chown root:kanidm ${tlsDir}/key.pem.new ${tlsDir}/chain.pem.new
        chmod 0440 ${tlsDir}/key.pem.new ${tlsDir}/chain.pem.new
        mv ${tlsDir}/key.pem.new ${tlsDir}/key.pem
        mv ${tlsDir}/chain.pem.new ${tlsDir}/chain.pem
      '';
    };

    # kanidmd (recover-account) and the kanidm client for admin tasks.
    environment.systemPackages = [ config.services.kanidm.package ];
  };
}
