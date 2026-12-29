{
  pkgs,
  hosts,
}:
let
  inherit (pkgs) lib;

  # Read what the Prometheus host loads, not where the rules are written.
  rulesText = lib.concatMapStrings builtins.readFile hosts.r730xd.config.services.prometheus.ruleFiles;
  dashboardText = builtins.readFile ../modules/features/grafana/assets/backup-assurance.json;

  missing = text: lib.filter (item: !lib.hasInfix item text);

  missingAlerts = missing rulesText (
    map (name: "- alert: ${name}\n") [
      "ResticBackupFailed"
      "ResticBackupStale"
      "ResticVerificationStale"
      "ResticRestoreTestStale"
    ]
  );

  missingMetrics = missing dashboardText [
    "nixlab_restic_backup_last_result"
    "nixlab_restic_backup_last_success_timestamp_seconds"
    "nixlab_restic_verify_last_result"
    "nixlab_restic_verify_last_success_timestamp_seconds"
    "nixlab_restic_restore_test_last_result"
    "nixlab_restic_restore_test_last_success_timestamp_seconds"
  ];
in
assert lib.assertMsg (
  missingAlerts == [ ]
) "Prometheus on r730xd does not load: ${toString missingAlerts}";
assert lib.assertMsg (
  missingMetrics == [ ]
) "Backup dashboard is missing: ${toString missingMetrics}";
pkgs.runCommand "backup-assurance-config-check" { } "touch $out"
