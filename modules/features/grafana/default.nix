{
  config,
  lib,
  pkgs,
  mkSecret,
  ssoSecretsFile,
  ...
}:

let
  cfg = config.modules.features.grafana;
  grafanaPort = config.services.grafana.settings.server.http_port or 3000;
  grafanaExposed = lib.elem grafanaPort config.networking.proxyBackendPorts;
  grafanaAnonymous = config.services.grafana.settings."auth.anonymous".enabled or false;
  grafanaSignup = config.services.grafana.settings.users.allow_sign_up or false;
  kanidmUrl = config.services.nixlab.grafana.kanidmUrl;
  publicUrl = "https://grafana.${config.networking.myDomain}/";

  # Loki tenant ID sent as X-Scope-OrgID. It is not a secret. Grafana only
  # accepts the header value in secureJsonData, so it is read through the file
  # provider instead of being written into the datasource YAML.
  lokiTenantFile = pkgs.writeText "loki-tenant-id" "nixlab";

  securityDashboard = pkgs.writeTextDir "security-posture.json" (
    builtins.readFile ./assets/security-posture.json
  );

  lokiDashboard = pkgs.writeTextDir "loki.json" (builtins.readFile ./assets/loki.json);

  diskHealthDashboard = pkgs.writeTextDir "disk-health.json" (
    builtins.readFile ./assets/disk-health.json
  );

  serverInventoryDashboard = pkgs.writeTextDir "server-inventory.json" (
    builtins.readFile ./assets/server-inventory.json
  );

  fleetCurrencyDashboard = pkgs.writeTextDir "fleet-currency.json" (
    builtins.readFile ./assets/fleet-currency.json
  );

  tailscaleDashboard = pkgs.writeTextDir "tailscale.json" (
    builtins.readFile ./dashboards/tailscale.json
  );
in
{
  imports = [ ./backup-assurance.nix ];

  options.modules.features.grafana.enable = lib.mkEnableOption "Grafana dashboards and alerting";

  options.services.nixlab.grafana.lokiUrl = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    description = "Loki URL to provision as a Grafana datasource, if any.";
  };

  options.services.nixlab.grafana.kanidmUrl = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    example = "https://auth.derezzed.info";
    description = ''
      Public URL of the Kanidm server (modules/features/kanidm.nix). When set,
      Grafana offers "Sign in with Kanidm" next to the local login form.
    '';
  };

  config = lib.mkIf cfg.enable {
    sops.secrets."grafana-oidc-client-secret" = lib.mkIf (kanidmUrl != null) (mkSecret {
      name = "grafana-oidc-client-secret";
      sopsFile = ssoSecretsFile;
      owner = "grafana";
      group = "grafana";
      restartUnits = [ "grafana.service" ];
    });

    sops.secrets."grafana-admin-password" = mkSecret {
      name = "grafana-admin-password";
      sopsFile = ../../../secrets/monitoring.yaml;
      owner = "grafana";
      group = "grafana";
      restartUnits = [ "grafana.service" ];
    };

    sops.secrets."grafana-secret-key" = mkSecret {
      name = "grafana-secret-key";
      sopsFile = ../../../secrets/monitoring.yaml;
      owner = "grafana";
      group = "grafana";
      restartUnits = [ "grafana.service" ];
    };

    services.grafana = {
      enable = true;

      settings = {
        server = {
          http_addr = config.networking.servicesBindAddress;
          http_port = 3000;
          # The OAuth redirect URL is built from root_url.
          root_url = lib.mkIf (kanidmUrl != null) publicUrl;
        };

        security = {
          admin_user = "aljam";
          admin_password = "$__file{/run/secrets/grafana-admin-password}";
          secret_key = "$__file{/run/secrets/grafana-secret-key}";
        };

        "auth.anonymous".enabled = false;

        users.allow_sign_up = false;

        log.filters = "search-manifest-watcher:error";

        # Single sign-on through Kanidm. The local login form stays as the
        # fallback. Members of grafana_admins get Admin, the rest Viewer; who
        # may sign in at all is decided in Kanidm (grafana_users).
        "auth.generic_oauth" = lib.mkIf (kanidmUrl != null) {
          enabled = true;
          name = "Kanidm";
          client_id = "grafana";
          client_secret = "$__file{${config.sops.secrets."grafana-oidc-client-secret".path}}";
          scopes = "openid profile email groups";
          auth_url = "${kanidmUrl}/ui/oauth2";
          token_url = "${kanidmUrl}/oauth2/token";
          api_url = "${kanidmUrl}/oauth2/openid/grafana/userinfo";
          use_pkce = true;
          use_refresh_token = true;
          allow_sign_up = true;
          login_attribute_path = "preferred_username";
          groups_attribute_path = "groups";
          role_attribute_path = "contains(grafana_role[*], 'Admin') && 'Admin' || 'Viewer'";
        };
      };

      provision.datasources.settings = {
        apiVersion = 1;

        deleteDatasources = [
          {
            name = "Prometheus";
            orgId = 1;
          }
          {
            name = "Loki";
            orgId = 1;
          }
        ];

        datasources = [
          {
            name = "Prometheus";
            uid = "prometheus";
            type = "prometheus";
            access = "proxy";
            url = "http://${config.networking.servicesBindAddress}:9090";
            isDefault = true;
            editable = false;
          }
        ]
        ++ lib.optionals (config.services.nixlab.grafana.lokiUrl != null) [
          {
            name = "Loki";
            uid = "loki";
            type = "loki";
            access = "proxy";
            url = config.services.nixlab.grafana.lokiUrl;
            jsonData.httpHeaderName1 = "X-Scope-OrgID";
            secureJsonData.httpHeaderValue1 = "$__file{${lokiTenantFile}}";
            editable = false;
          }
        ];
      };

      provision.dashboards.settings = {
        apiVersion = 1;

        providers = [
          {
            name = "NixLab security";
            options = {
              path = securityDashboard;
              foldersFromFilesStructure = false;
            };
          }

          {
            name = "NixLab logs";
            options = {
              path = lokiDashboard;
              foldersFromFilesStructure = false;
            };
          }

          {
            name = "NixLab disk health";
            options = {
              path = diskHealthDashboard;
              foldersFromFilesStructure = false;
            };
          }

          {
            name = "NixLab server inventory";
            options = {
              path = serverInventoryDashboard;
              foldersFromFilesStructure = false;
            };
          }

          {
            name = "NixLab deployment freshness";
            options = {
              path = fleetCurrencyDashboard;
              foldersFromFilesStructure = false;
            };
          }

          {
            name = "NixLab Tailscale";
            options = {
              path = tailscaleDashboard;
              foldersFromFilesStructure = false;
            };
          }
        ];
      };
    };

    roles.security.systemdHardenedServices = [ "grafana" ];

    systemd.services.grafana.serviceConfig = {
      ReadWritePaths = [ "/var/lib/grafana" ];
    };

    networking.proxyBackendPorts = [ 3000 ];

    assertions = [
      {
        assertion = !grafanaExposed || !grafanaAnonymous;
        message = "Grafana must disable anonymous access when exposed through the HAProxy backend allowlist.";
      }

      {
        assertion = !grafanaExposed || !grafanaSignup;
        message = "Grafana must disable self-registration when exposed through the HAProxy backend allowlist.";
      }
    ];
  };
}
