{
  config,
  lib,
  pkgs,
  ...
}:

{
  imports = [
    ./hardware-configuration.nix
    ../../modules/hardware/dell-poweredge.nix
    ../../modules/roles/server-core.nix
    ../../modules/features/libvirt.nix
    ../../modules/features/postgres.nix
    ../../modules/features/forgejo.nix
    ../../modules/features/kanidm.nix
    ../../modules/features/forgejo-runner.nix
    ../../modules/features/ups.nix
    ../../modules/features/disk-health.nix
  ];

  environment.systemPackages = with pkgs; [
    smartmontools
  ];

  # r820 runs the VMs; the other servers have none and do not run libvirt.
  # Managed from an authorized desktop over SSH.
  modules.features.libvirt.remoteManagement.enable = true;
  modules.features.libvirt.adminUsers = [ "aljam" ];

  modules.features.postgres = {
    enable = true;
    listenAddress = config.networking.fleet.r820.ip;

    ensureDatabases = [
      "matrix-synapse"
      "admin"
      "peertube"
    ];

    ensureUsers = [
      {
        name = "matrix-synapse";
        ensureDBOwnership = true;
      }
      {
        name = "admin";
        ensureDBOwnership = true;
      }
      {
        name = "peertube";
        ensureDBOwnership = true;
      }
    ];

    allowedClients = [
      {
        database = "matrix-synapse";
        user = "matrix-synapse";
        address = "${config.networking.fleet.r730xd.ip}/32";
      }
      {
        database = "peertube";
        user = "peertube";
        address = "${config.networking.fleet.r730xd.ip}/32";
      }
    ];
  };

  # PeerTube (r730xd) needs these extensions in its database. The role
  # password is managed out-of-band: secrets/peertube.yaml is not encrypted
  # for r820, so it is set once with `ALTER ROLE peertube PASSWORD '…'`.
  systemd.services.postgresql-peertube-extensions = {
    description = "Ensure PeerTube PostgreSQL extensions";
    # ensureDatabases runs in postgresql-setup.service; the database must exist first.
    after = [ "postgresql-setup.service" ];
    requires = [ "postgresql-setup.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      UMask = "0077";
    };
    path = with pkgs; [
      postgresql
      util-linux
    ];
    script = ''
      runuser -u postgres -- psql \
        --set=ON_ERROR_STOP=1 \
        --username=postgres \
        --dbname=peertube <<'SQL'
        CREATE EXTENSION IF NOT EXISTS pg_trgm;
        CREATE EXTENSION IF NOT EXISTS unaccent;
      SQL
    '';
  };

  # Only members of `users` may connect to the Nix daemon. Nobody besides
  # root is a trusted user.
  nix.settings.allowed-users = [ "@users" ];

  modules.features.disk-health = {
    enable = true;
    autoDiscover = true;
  };

  # Private git mirror of the GitHub repository at https://git.derezzed.info.
  # r820 only runs PostgreSQL, so it is the lightest server, and the mirror
  # lives away from r730xd, which holds the other services and the monitoring.
  modules.features.forgejo = {
    enable = true;
    # "Sign in with kanidm" (docs/runbooks/sso.md).
    kanidmUrl = "https://auth.${config.networking.myDomain}";
  };

  # Single sign-on at https://auth.derezzed.info (docs/runbooks/sso.md).
  modules.features.kanidm.enable = true;
  # CI for the mirror: one host-mode runner running .forgejo/workflows/ci.yml.
  modules.features.forgejo-runner.enable = true;

  # Canary for the nightly-upgrade rollback (modules/features/upgrade-rollback.nix).
  # r820 is the lightest server; r730 and r730xd get the same line in later PRs.
  modules.features.upgrade-rollback.enable = true;

  # The rack UPS (APC Smart-UPS 2200) is plugged into this host by USB. r820
  # shuts down last, after r730 and r730xd (modules/features/ups.nix).
  modules.features.ups = {
    enable = true;
    role = "primary";
  };

  # Nightly Forgejo dump (01:30, see modules/features/forgejo.nix). It has its
  # own repository because the restore test restores the latest snapshot of
  # the whole repository and checks that this job's path is in it.
  modules.features.restic-backup.jobs.forgejo = {
    repository = "/var/lib/restic-backup/forgejo-repo";
    paths = [ config.services.forgejo.dump.backupDir ];
    schedule = "*-*-* 02:15:00";
    randomizedDelay = "10m";
  };

  # Kanidm's online backup (06:00 UTC, see modules/features/kanidm.nix), in
  # its own repository like the forgejo job.
  modules.features.restic-backup.jobs.kanidm = {
    repository = "/var/lib/restic-backup/kanidm-repo";
    paths = [ config.services.kanidm.server.settings.online_backup.path ];
    schedule = "*-*-* 02:45:00";
    randomizedDelay = "10m";
  };
}
