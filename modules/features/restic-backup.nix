{
  lib,
  config,
  pkgs,
  mkSecret,
  ...
}:
let
  cfg = config.modules.features.restic-backup;
  backupUser = "restic-backup";
  backupGroup = "restic-backup";
  passwordFile = config.sops.secrets.restic-backup-password.path;
  lockFile = "/run/restic-backup.lock";
  cacheDirectory = "/var/lib/restic-backup/cache";
  metricsDirectory = config.modules.features.node-exporter.textfileDirectory;

  jobModule = {
    options = {
      repository = lib.mkOption {
        type = lib.types.str;
        default = "/var/lib/restic-backup/repo";
        description = ''
          Restic repository used by this backup job. The default is the
          host-local repository created by this module. Override it when a
          job needs a dedicated repository, as the r820 Forgejo and Kanidm
          jobs do.
        '';
      };

      paths = lib.mkOption {
        type = with lib.types; nonEmptyListOf str;
        description = "Filesystem paths included in this backup job.";
      };

      excludes = lib.mkOption {
        type = with lib.types; listOf str;
        default = [ ];
        description = "Patterns passed to `restic backup` with `--exclude`.";
      };

      preBackupScript = lib.mkOption {
        type = lib.types.lines;
        default = "";
        description = "Commands run before `restic backup`. Use this to create consistent application dumps.";
      };

      prune = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Whether to prune removed snapshots after applying retention.
          Pruning can be expensive; disabling it lets `restic forget` mark
          snapshots for later removal without rewriting repository data.
        '';
      };

      runtimePackages = lib.mkOption {
        type = with lib.types; listOf package;
        default = [ ];
        description = "Additional packages required by this job pre-backup script. Keep this limited to the packages actually needed.";
      };

      schedule = lib.mkOption {
        type = lib.types.str;
        default = "*-*-* 03:30:00";
        description = "systemd timer calendar specification.";
      };

      randomizedDelay = lib.mkOption {
        type = lib.types.str;
        default = "15m";
        description = "Random delay between scheduled runs.";
      };

      verifySchedule = lib.mkOption {
        type = lib.types.str;
        default = "Sun *-*-* 04:30:00";
        description = "systemd timer calendar specification for repository integrity verification.";
      };

      verifyRandomizedDelay = lib.mkOption {
        type = lib.types.str;
        default = "30m";
        description = "Random delay between scheduled verification runs.";
      };

      verifyDataSubset = lib.mkOption {
        type = lib.types.str;
        default = "10%";
        description = "Fraction of repository data read during each integrity verification run.";
      };

      restoreSchedule = lib.mkOption {
        type = lib.types.str;
        default = "*-*-01 05:30:00";
        description = "systemd timer calendar specification for the isolated restore test.";
      };

      restoreRandomizedDelay = lib.mkOption {
        type = lib.types.str;
        default = "30m";
        description = "Random delay between scheduled restore-test runs.";
      };

      requires = lib.mkOption {
        type = with lib.types; listOf str;
        default = [ ];
        description = "systemd units required by this backup job.";
      };

      after = lib.mkOption {
        type = with lib.types; listOf str;
        default = [ ];
        description = "systemd units required by this backup job.";
      };

      retention = {
        keepDaily = lib.mkOption {
          type = lib.types.ints.positive;
          default = 7;
        };

        keepWeekly = lib.mkOption {
          type = lib.types.ints.positive;
          default = 4;
        };

        keepMonthly = lib.mkOption {
          type = lib.types.ints.positive;
          default = 6;
        };
      };
    };
  };

  resticCommonArgs =
    job:
    "--repo ${lib.escapeShellArg job.repository} "
    + "--password-file ${lib.escapeShellArg passwordFile}";

  resultMetricHelpers = prefix: name: successTimestamp: ''
    write_result_metrics() {
      local result="$1"
      local duration="$2"
      local success_timestamp="$3"

      cat > "$metric_tmp" <<EOF
    # HELP nixlab_restic_${prefix}_last_success_timestamp_seconds Unix time of the last successful Restic ${prefix}.
    # TYPE nixlab_restic_${prefix}_last_success_timestamp_seconds gauge
    nixlab_restic_${prefix}_last_success_timestamp_seconds{job="${name}"} $success_timestamp

    # HELP nixlab_restic_${prefix}_last_result Result of the latest Restic ${prefix}.
    # TYPE nixlab_restic_${prefix}_last_result gauge
    nixlab_restic_${prefix}_last_result{job="${name}"} $result

    # HELP nixlab_restic_${prefix}_duration_seconds Duration of the latest Restic ${prefix}.
    # TYPE nixlab_restic_${prefix}_duration_seconds gauge
    nixlab_restic_${prefix}_duration_seconds{job="${name}"} $duration
    EOF

      install -o node-exporter -g node-exporter -m 0644 \
        "$metric_tmp" "$metric_file"
      rm -f "$metric_tmp"
    }

    report_failure() {
      write_result_metrics 0 "$(($(date +%s) - start_time))" "$success_timestamp"
      exit 1
    }
  '';

  backupScript =
    name: job:
    let
      commonArgs = resticCommonArgs job;
      metricFile = "${metricsDirectory}/restic-backup-${name}.prom";

      initCommand =
        if lib.hasPrefix "/" job.repository then
          ''
            if [[ ! -f ${lib.escapeShellArg job.repository}/config ]]; then
              runuser -u ${backupUser} -- restic init ${commonArgs}
            fi
          ''
        else
          "";
    in
    pkgs.writeShellApplication {
      name = "restic-backup-${name}";
      runtimeInputs = [
        pkgs.restic
        pkgs.util-linux
        pkgs.coreutils
        pkgs.gawk
      ]
      ++ job.runtimePackages;
      text = resultMetricHelpers "backup" name 0 + ''
        set -euo pipefail

        metric_file=${lib.escapeShellArg metricFile}
        metric_tmp="$(mktemp)"
        success_timestamp=0
        start_time=$(date +%s)

        if [[ -s "$metric_file" ]]; then
          success_timestamp="$(
            awk '$1 == "nixlab_restic_backup_last_success_timestamp_seconds{job=\"${name}\"}" { print $2; exit }' \
              "$metric_file"
          )"
        fi

        trap report_failure ERR

        if [[ ! -s "$metric_file" ]]; then
          write_result_metrics 0 0 0
        fi

        exec 9>${lib.escapeShellArg lockFile}
        flock 9

        ${initCommand}

        ${job.preBackupScript}

        restic backup ${commonArgs} ${
          lib.concatMapStringsSep " " (pattern: "--exclude ${lib.escapeShellArg pattern}") job.excludes
        } ${lib.concatMapStringsSep " " (path: lib.escapeShellArg path) job.paths}

        restic forget ${commonArgs} --keep-daily ${toString job.retention.keepDaily} --keep-weekly ${toString job.retention.keepWeekly} --keep-monthly ${toString job.retention.keepMonthly}${lib.optionalString job.prune " --prune"}

        write_result_metrics 1 "$(($(date +%s) - start_time))" "$(date +%s)"
        trap - ERR
      '';
    };

  verifyScript =
    name: job:
    let
      commonArgs = resticCommonArgs job;
      metricFile = "${metricsDirectory}/restic-verify-${name}.prom";
    in
    pkgs.writeShellApplication {
      name = "restic-verify-${name}";
      runtimeInputs = [
        pkgs.restic
        pkgs.util-linux
        pkgs.coreutils
        pkgs.gawk
      ];
      text = resultMetricHelpers "verify" name 0 + ''
        set -euo pipefail

        metric_file=${lib.escapeShellArg metricFile}
        metric_tmp="$(mktemp)"
        success_timestamp=0
        start_time=$(date +%s)

        if [[ -s "$metric_file" ]]; then
          success_timestamp="$(
            awk '$1 == "nixlab_restic_verify_last_success_timestamp_seconds{job=\"${name}\"}" { print $2; exit }' \
              "$metric_file"
          )"
        fi

        trap report_failure ERR

        if [[ ! -s "$metric_file" ]]; then
          write_result_metrics 0 0 0
        fi

        exec 9>${lib.escapeShellArg lockFile}
        flock 9

        restic check ${commonArgs} --read-data-subset=${lib.escapeShellArg job.verifyDataSubset}

        write_result_metrics 1 "$(($(date +%s) - start_time))" "$(date +%s)"
        trap - ERR
      '';
    };

  restoreTestScript =
    name: job:
    let
      commonArgs = resticCommonArgs job;
      metricFile = "${metricsDirectory}/restic-restore-test-${name}.prom";

      pathChecks = lib.concatMapStringsSep "\n" (path: ''
        if [[ ! -e "$restore_dir/${lib.escapeShellArg (lib.removePrefix "/" path)}" ]]; then
          echo "restic-restore-test-${name}: expected restored path missing: ${lib.escapeShellArg path}" >&2
          exit 1
        fi
        if [[ -z "$(find "$restore_dir/${lib.escapeShellArg (lib.removePrefix "/" path)}" -type f -print -quit)" ]]; then
          echo "restic-restore-test-${name}: restored path contains no files: ${lib.escapeShellArg path}" >&2
          exit 1
        fi
      '') job.paths;
    in
    pkgs.writeShellApplication {
      name = "restic-restore-test-${name}";
      runtimeInputs = [
        pkgs.restic
        pkgs.util-linux
        pkgs.coreutils
        pkgs.gawk
        pkgs.findutils
      ];
      text = resultMetricHelpers "restore_test" name 0 + ''
        set -euo pipefail

        metric_file=${lib.escapeShellArg metricFile}
        metric_tmp="$(mktemp)"
        success_timestamp=0
        start_time=$(date +%s)

        if [[ -s "$metric_file" ]]; then
          success_timestamp="$(
            awk '$1 == "nixlab_restic_restore_test_last_success_timestamp_seconds{job=\"${name}\"}" { print $2; exit }' \
              "$metric_file"
          )"
        fi

        trap report_failure ERR

        if [[ ! -s "$metric_file" ]]; then
          write_result_metrics 0 0 0
        fi

        exec 9>${lib.escapeShellArg lockFile}
        flock 9

        restore_dir="$(mktemp -d "${lib.escapeShellArg cacheDirectory}/restore-test-${name}.XXXXXX")"
        cleanup() {
          rm -rf -- "$restore_dir"
        }
        trap cleanup EXIT

        # Several jobs can share one repository. Plain "latest" is the newest
        # snapshot of any job, so pick the newest snapshot that contains this
        # job's path instead.
        restic restore latest ${commonArgs} ${
          lib.concatMapStringsSep " " (path: "--path ${lib.escapeShellArg path}") job.paths
        } --target "$restore_dir"

        ${pathChecks}

        write_result_metrics 1 "$(($(date +%s) - start_time))" "$(date +%s)"
        trap - ERR
      '';
    };
in
{
  options.modules.features.restic-backup = {
    enable = lib.mkEnableOption "local Restic backups";

    jobs = lib.mkOption {
      type = with lib.types; attrsOf (submodule jobModule);
      default = { };
      description = "Named local Restic backup jobs.";
    };
  };

  config = lib.mkIf cfg.enable {
    roles.security.systemdHardenedServices = lib.concatMap (name: [
      "restic-backup-${name}"
      "restic-verify-${name}"
      "restic-restore-test-${name}"
    ]) (lib.attrNames cfg.jobs);

    users.groups.${backupGroup} = { };

    # No createHome: it resets the home to mode 700 and fights the tmpfiles
    # rule below, which must keep /var/lib/restic-backup at 0711 so that
    # postgres can reach its dump directory.
    users.users.${backupUser} = {
      isSystemUser = true;
      group = backupGroup;
      home = "/var/lib/${backupUser}";
    };

    sops.secrets.restic-backup-password = mkSecret {
      name = "restic-backup-password";
      sopsFile = ../../secrets/backups.yaml;
      owner = backupUser;
      group = backupGroup;
    };

    systemd.tmpfiles.rules = [
      "d /var/lib/restic-backup 0711 restic-backup restic-backup - -"
      "d /var/lib/restic-backup/cache 0700 restic-backup restic-backup - -"
      "d /var/lib/restic-backup/postgresql 0730 postgres restic-backup - -"
      "d /var/lib/restic-backup/repo 0700 restic-backup restic-backup - -"
      # The units list the lock in ReadWritePaths, and systemd refuses to start
      # a unit whose ReadWritePaths entry is missing. /run is empty after a
      # reboot, so the lock must exist before the first job runs.
      "f ${lockFile} 0600 root root - -"
    ];

    systemd.services = lib.mkMerge (
      lib.mapAttrsToList (name: job: {
        "restic-backup-${name}" = {
          description = "Restic backup: ${name}";
          requires = job.requires;
          after = [ "sops-nix.service" ] ++ job.after;
          # Deliberately no `wantedBy`: the timer below is the only trigger.
          # A oneshot unit wanted by multi-user.target reruns on every boot and
          # on every `nixos-rebuild switch`.

          environment = {
            RESTIC_CACHE_DIR = cacheDirectory;
          };

          serviceConfig = {
            Type = "oneshot";
            User = "root";
            SupplementaryGroups = [ "node-exporter" ];
            ExecStart = lib.getExe (backupScript name job);
            # The shared hardening hides /home. A job that backs up /home must
            # be able to read it, or restic silently saves an empty snapshot.
            ProtectHome = if lib.any (lib.hasPrefix "/home") job.paths then "read-only" else true;
            # Pre-backup scripts may use `runuser` to execute application dumps
            # as another user. `runuser` requires a privileged UID transition,
            # which `NoNewPrivileges` forbids. Override the shared hardening
            # default only for backup jobs; verification and restore tests do
            # not use `runuser`.
            NoNewPrivileges = false;
            ReadWritePaths = [
              "/var/lib/restic-backup"
              "/run/restic-backup.lock"
              metricsDirectory
            ];
          };
        };

        "restic-verify-${name}" = {
          description = "Verify Restic repository integrity: ${name}";
          requires = job.requires;
          after = [ "sops-nix.service" ] ++ job.after;

          environment = {
            RESTIC_CACHE_DIR = cacheDirectory;
          };

          serviceConfig = {
            Type = "oneshot";
            User = "root";
            SupplementaryGroups = [ "node-exporter" ];
            ExecStart = lib.getExe (verifyScript name job);
            ReadWritePaths = [
              "/var/lib/restic-backup"
              "/run/restic-backup.lock"
              metricsDirectory
            ];
          };
        };

        "restic-restore-test-${name}" = {
          description = "Validate Restic restore readiness: ${name}";
          requires = job.requires;
          after = [ "sops-nix.service" ] ++ job.after;

          environment = {
            RESTIC_CACHE_DIR = cacheDirectory;
          };

          serviceConfig = {
            Type = "oneshot";
            User = "root";
            SupplementaryGroups = [ "node-exporter" ];
            ExecStart = lib.getExe (restoreTestScript name job);
            ReadWritePaths = [
              "/var/lib/restic-backup"
              "/run/restic-backup.lock"
              metricsDirectory
            ];
          };
        };
      }) cfg.jobs
    );

    systemd.timers = lib.mkMerge (
      lib.mapAttrsToList (name: job: {
        "restic-backup-${name}" = {
          description = "Run Restic backup: ${name}";
          wantedBy = [ "timers.target" ];

          timerConfig = {
            OnCalendar = job.schedule;
            Persistent = true;
            RandomizedDelaySec = job.randomizedDelay;
          };
        };

        "restic-verify-${name}" = {
          description = "Verify Restic repository integrity: ${name}";
          wantedBy = [ "timers.target" ];

          timerConfig = {
            OnCalendar = job.verifySchedule;
            Persistent = true;
            RandomizedDelaySec = job.verifyRandomizedDelay;
          };
        };

        "restic-restore-test-${name}" = {
          description = "Validate Restic restore readiness: ${name}";
          wantedBy = [ "timers.target" ];

          timerConfig = {
            OnCalendar = job.restoreSchedule;
            Persistent = true;
            RandomizedDelaySec = job.restoreRandomizedDelay;
          };
        };
      }) cfg.jobs
    );
  };
}
