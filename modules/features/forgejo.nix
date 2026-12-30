# Forgejo: a small private git forge. Its job here is to hold an automatic
# pull mirror of the GitHub repository, so the flake survives a GitHub outage
# or account lockout. It is not a second place to work.
#
# - SQLite, no registration, sign-in required to view anything, no SSH server.
#   Git is used over HTTPS only.
# - Listens on servicesBindAddress and is reached through the pfSense HAProxy
#   like the other web services (networking.proxyBackendPorts).
# - forgejo-bootstrap is an idempotent oneshot. It makes sure the admin user
#   exists with the password from sops and that the pull mirror exists.
#   Forgejo then re-syncs the mirror itself on mirror.interval. With
#   kanidmUrl set it also adds the "kanidm" login source (docs/runbooks/sso.md).
# - A nightly "forgejo dump" gives restic a consistent copy of the database and
#   repositories; the restic job itself is declared in the host configuration.
{
  lib,
  config,
  pkgs,
  mkSecret,
  ...
}:
let
  cfg = config.modules.features.forgejo;
  fcfg = config.services.forgejo;

  port = 3000;
  domain = "git.${config.networking.myDomain}";
  baseUrl = "http://${config.networking.servicesBindAddress}:${toString port}";

  bootstrap = pkgs.writeShellApplication {
    name = "forgejo-bootstrap";
    runtimeInputs = [
      fcfg.package
      pkgs.coreutils
      pkgs.curl
      pkgs.gawk
      pkgs.gnugrep
      pkgs.jq
    ];
    text = builtins.readFile ./forgejo-bootstrap.sh;
  };
in
{
  options.modules.features.forgejo = {
    enable = lib.mkEnableOption "Forgejo with a pull mirror of the GitHub repository";

    adminUser = lib.mkOption {
      type = lib.types.str;
      default = "aljam";
      description = "Administrator account and mirror owner. Forgejo reserves the name \"admin\".";
    };

    adminEmail = lib.mkOption {
      type = lib.types.str;
      default = "forgejo@${config.networking.myDomain}";
      description = "Email address of the administrator account. Nothing is ever mailed to it.";
    };

    kanidmUrl = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "https://auth.derezzed.info";
      description = ''
        Public URL of the Kanidm server (kanidm.nix). When set, Forgejo offers
        "Sign in with kanidm" next to the local login form. Kanidm accounts
        cannot register; they link to an existing Forgejo user on first login.
      '';
    };

    mirror = {
      source = lib.mkOption {
        type = lib.types.str;
        default = "https://github.com/aljam/nixlab.git";
        description = "Public repository to mirror. A private repository would need a token and is not supported.";
      };

      name = lib.mkOption {
        type = lib.types.str;
        default = "nixlab";
        description = "Name of the mirror repository under the administrator account.";
      };

      interval = lib.mkOption {
        type = lib.types.str;
        default = "1h";
        description = "How often Forgejo fetches from the source. Must be at least MIN_INTERVAL (10m).";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    networking.proxyBackendPorts = [ port ];

    # nixpkgs already sandboxes forgejo. The shared profile uses mkDefault, so
    # those stronger unit settings stay in place.
    roles.security.systemdHardenedServices = [
      "forgejo"
      "forgejo-bootstrap"
    ];

    sops.secrets."forgejo-admin-password" = mkSecret {
      name = "forgejo-admin-password";
      sopsFile = ../../secrets/forgejo.yaml;
      owner = fcfg.user;
      group = fcfg.group;
      restartUnits = [ "forgejo-bootstrap.service" ];
    };

    # The key Kanidm reads as kanidm-forgejo-client-secret.
    sops.secrets."forgejo-oidc-client-secret" = lib.mkIf (cfg.kanidmUrl != null) (mkSecret {
      name = "forgejo-oidc-client-secret";
      sopsFile = ../../secrets/kanidm.yaml;
      key = "kanidm-forgejo-client-secret";
      owner = fcfg.user;
      group = fcfg.group;
      restartUnits = [ "forgejo-bootstrap.service" ];
    });

    services.forgejo = {
      enable = true;
      database.type = "sqlite3";
      lfs.enable = false;

      # Consistent archive of the database and repositories for restic.
      # tmpfiles removes archives older than "age", so only a few stay on disk.
      # Uncompressed on purpose: restic deduplicates a plain tar across days,
      # but not a compressed archive.
      dump = {
        enable = true;
        interval = "01:30";
        type = "tar";
        age = "3d";
      };

      settings = {
        server = {
          DOMAIN = domain;
          ROOT_URL = "https://${domain}/";
          HTTP_ADDR = config.networking.servicesBindAddress;
          HTTP_PORT = port;
          DISABLE_SSH = true;
        };

        service = {
          DISABLE_REGISTRATION = true;
          REQUIRE_SIGNIN_VIEW = true;
          # Sign in through Kanidm only, and use tokens (not passwords) for
          # git and the API. The admin password stays in sync for break-glass.
          ENABLE_INTERNAL_SIGNIN = cfg.kanidmUrl == null;
          ENABLE_BASIC_AUTHENTICATION = false;
        };

        session.COOKIE_SECURE = true;

        mirror = {
          ENABLED = true;
          DEFAULT_INTERVAL = cfg.mirror.interval;
          MIN_INTERVAL = "10m";
        };

        # Pull mirrors may only be created from GitHub.
        migrations.ALLOWED_DOMAINS = "github.com";

        # Turned on by forgejo-runner.nix.
        actions.ENABLED = lib.mkDefault false;
        packages.ENABLED = false;
        other.SHOW_FOOTER_VERSION = false;
      };
    };

    systemd.services.forgejo-bootstrap = {
      description = "Ensure the Forgejo admin user and the GitHub pull mirror exist";
      wantedBy = [ "multi-user.target" ];
      after = [ "forgejo.service" ] ++ lib.optional config.services.kanidm.server.enable "kanidm.service";
      requires = [ "forgejo.service" ];

      environment = {
        FORGEJO_WORK_DIR = fcfg.stateDir;
        FORGEJO_CUSTOM = fcfg.customDir;
        HOME = fcfg.stateDir;
        FORGEJO_URL = baseUrl;
        FORGEJO_ADMIN_USER = cfg.adminUser;
        FORGEJO_ADMIN_EMAIL = cfg.adminEmail;
        MIRROR_SOURCE = cfg.mirror.source;
        MIRROR_NAME = cfg.mirror.name;
        MIRROR_INTERVAL = cfg.mirror.interval;
      }
      // lib.optionalAttrs (cfg.kanidmUrl != null) {
        OIDC_DISCOVERY_URL = "${cfg.kanidmUrl}/oauth2/openid/forgejo/.well-known/openid-configuration";
      };

      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        User = fcfg.user;
        Group = fcfg.group;
        WorkingDirectory = fcfg.stateDir;
        ExecStart = lib.getExe bootstrap;
        TimeoutStartSec = "10min";

        # The password is handed over as a credential and never appears in
        # argv or the environment.
        LoadCredential = [
          "admin-password:${config.sops.secrets."forgejo-admin-password".path}"
        ]
        ++
          lib.optional (cfg.kanidmUrl != null)
            "oidc-client-secret:${config.sops.secrets."forgejo-oidc-client-secret".path}";
        RuntimeDirectory = "forgejo-bootstrap";
        RuntimeDirectoryMode = "0700";

        # The Forgejo CLI opens the SQLite database directly.
        ReadWritePaths = [ fcfg.stateDir ];
        CapabilityBoundingSet = [ "" ];
        RestrictNamespaces = true;
        RestrictAddressFamilies = [
          "AF_UNIX"
          "AF_INET"
          "AF_INET6"
        ];
        SystemCallArchitectures = "native";
      };
    };
  };
}
