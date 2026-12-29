{
  pkgs,
  hosts,
}:
let
  inherit (pkgs) lib;

  assuranceHosts = lib.filterAttrs (
    _: value:
    lib.attrByPath [
      "config"
      "modules"
      "features"
      "backup-assurance"
      "enable"
    ] false value
  ) hosts;

  expectedHosts = [
    "navi"
    "oryx"
  ];

  check = condition: message: if condition then true else throw message;

  prerequisiteChecks = lib.mapAttrsToList (
    hostname: host:
    check (
      host.config.modules.features.restic-backup.enable
      && host.config.modules.features.node-exporter.enable
    ) "${hostname} enables backup-assurance without restic-backup and node-exporter."
  ) assuranceHosts;

  hostChecks = map (
    hostname:
    check (lib.elem hostname (builtins.attrNames assuranceHosts)) "Expected host ${hostname} does not enable backup-assurance."
  ) expectedHosts;

  dashboardText = builtins.readFile ../modules/features/grafana/assets/backup-assurance.json;
  dashboard = builtins.fromJSON dashboardText;
  rulesText = lib.concatLines (
    lib.concatMap (host: host.config.services.prometheus.rules) (builtins.attrValues assuranceHosts)
  );

  expectedAlerts = [
    "ResticBackupNeverSucceeded"
    "ResticBackupFailed"
    "ResticBackupStale"
    "ResticVerificationFailed"
    "ResticVerificationStale"
    "ResticRestoreTestFailed"
    "ResticRestoreTestStale"
  ];

  expectedMetrics = [
    "nixlab_restic_backup_last_result"
    "nixlab_restic_backup_last_success_timestamp_seconds"
    "nixlab_restic_verify_last_result"
    "nixlab_restic_verify_last_success_timestamp_seconds"
    "nixlab_restic_restore_test_last_result"
    "nixlab_restic_restore_test_last_success_timestamp_seconds"
  ];

  alertChecks = map (
    alert:
    check (lib.hasInfix "alert: ${alert}\n" rulesText) "Backup-assurance rules are missing alert: ${alert}"
  ) expectedAlerts;

  metricChecks = map (
    metric:
    check (lib.hasInfix metric dashboardText) "Backup-assurance dashboard is missing metric: ${metric}"
  ) expectedMetrics;

  checks = [
    (check (assuranceHosts != { }) "No host enables backup-assurance.")
    (check (dashboard.uid == "backup-assurance") "Grafana dashboard has an unexpected UID.")
    (check (dashboard.title == "Backup Assurance") "Grafana dashboard has an unexpected title.")
  ]
  ++ hostChecks
  ++ prerequisiteChecks
  ++ alertChecks
  ++ metricChecks;
in
builtins.deepSeq checks pkgs.runCommand "backup-assurance-config-check" { } ''
  touch $out
''
