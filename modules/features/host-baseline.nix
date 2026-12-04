{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib)
    mkEnableOption
    mkIf
    mkOption
    types
    ;
  textfileDirectory = config.modules.features.node-exporter.textfileDirectory;

  cfg = config.modules.features.host-baseline;

  systemctl = lib.getExe' pkgs.systemd "systemctl";
  ausearch = lib.getExe' pkgs.audit "ausearch";
  sshd = lib.getExe' pkgs.openssh "sshd";
  awk = lib.getExe' pkgs.gawk "awk";
  find = lib.getExe' pkgs.findutils "find";
  grep = lib.getExe' pkgs.gnugrep "grep";
  df = lib.getExe' pkgs.coreutils "df";

  baselineScript = pkgs.writers.writeBash "nixlab-host-baseline" ''
    set -euo pipefail

    output="${textfileDirectory}/nixlab-host-baseline.prom"
    tmp="$output.tmp"

    failed_system_units="$(${systemctl} --failed --no-legend | wc -l)"
    # `journalctl --disk-usage` prints only a human-readable size, so sum the
    # journal file sizes instead. Missing directories are not an error.
    journal_usage_bytes="$(
      { ${find} /var/log/journal /run/log/journal -type f -printf '%s\n' 2>/dev/null || true; } \
        | ${awk} '{ total += $1 } END { print total + 0 }'
    )"

    root_usage_percent="$(${df} --output=pcent / | tail -n 1 | tr -d ' %')"

    audit_records_recent=1
    if [ ! -d /var/log/audit ] || [ -z "$(${find} /var/log/audit -type f -mmin -1440 -print -quit)" ]; then
      audit_records_recent=0
    fi

    # Recent OpenSSH prints `sshd -T` keywords in mixed case (PermitRootLogin no),
    # older releases in lower case, so match without regard to case.
    ssh_hardening_ok=1
    ssh_config="$(${sshd} -T 2>/dev/null || true)"
    if ! ${grep} -qi '^passwordauthentication no$' <<<"$ssh_config" \
      || ! ${grep} -qi '^kbdinteractiveauthentication no$' <<<"$ssh_config" \
      || ! ${grep} -qi '^permitrootlogin no$' <<<"$ssh_config"; then
      ssh_hardening_ok=0
    fi

    privileged_events="$(${ausearch} -k sudo-execution -ts recent 2>/dev/null | ${grep} -c '^----' || true)"
    identity_events="$(${ausearch} -k identity-change -ts recent 2>/dev/null | ${grep} -c '^----' || true)"

    journal_usage_exceeded=0
    if [ "$journal_usage_bytes" -gt "${toString cfg.journalUsageLimitBytes}" ]; then
      journal_usage_exceeded=1
    fi

    filesystem_usage_exceeded=0
    if [ "$root_usage_percent" -ge "${toString cfg.filesystemUsageThresholdPercent}" ]; then
      filesystem_usage_exceeded=1
    fi

    cat > "$tmp" <<EOF
    # HELP nixlab_host_baseline_failed_system_units Number of failed system units.
    # TYPE nixlab_host_baseline_failed_system_units gauge
    nixlab_host_baseline_failed_system_units $failed_system_units

    # HELP nixlab_host_baseline_journal_usage_bytes Journal disk usage in bytes.
    # TYPE nixlab_host_baseline_journal_usage_bytes gauge
    nixlab_host_baseline_journal_usage_bytes $journal_usage_bytes

    # HELP nixlab_host_baseline_journal_usage_exceeded Whether journal usage exceeds its configured limit.
    # TYPE nixlab_host_baseline_journal_usage_exceeded gauge
    nixlab_host_baseline_journal_usage_exceeded $journal_usage_exceeded

    # HELP nixlab_host_baseline_root_filesystem_usage_percent Root filesystem usage percentage.
    # TYPE nixlab_host_baseline_root_filesystem_usage_percent gauge
    nixlab_host_baseline_root_filesystem_usage_percent $root_usage_percent

    # HELP nixlab_host_baseline_filesystem_usage_exceeded Whether root filesystem usage exceeds its configured threshold.
    # TYPE nixlab_host_baseline_filesystem_usage_exceeded gauge
    nixlab_host_baseline_filesystem_usage_exceeded $filesystem_usage_exceeded

    # HELP nixlab_host_baseline_audit_records_recent Whether audit records are recent.
    # TYPE nixlab_host_baseline_audit_records_recent gauge
    nixlab_host_baseline_audit_records_recent $audit_records_recent

    # HELP nixlab_host_baseline_ssh_hardening_ok Whether SSH hardening is intact.
    # TYPE nixlab_host_baseline_ssh_hardening_ok gauge
    nixlab_host_baseline_ssh_hardening_ok $ssh_hardening_ok

    # HELP nixlab_host_baseline_privileged_events Recent privileged events.
    # TYPE nixlab_host_baseline_privileged_events gauge
    nixlab_host_baseline_privileged_events $privileged_events

    # HELP nixlab_host_baseline_identity_events Recent identity-change events.
    # TYPE nixlab_host_baseline_identity_events gauge
    nixlab_host_baseline_identity_events $identity_events
    EOF

    mv "$tmp" "$output"
  '';
in
{
  options.modules.features.host-baseline = {
    enable = mkEnableOption "host security baseline audit";

    journalUsageLimitBytes = mkOption {
      type = types.int;
      default = 1073741824;
      description = "Maximum journal disk usage in bytes before alerting.";
    };

    filesystemUsageThresholdPercent = mkOption {
      type = types.int;
      default = 85;
      description = "Filesystem usage percentage before alerting.";
    };
  };

  config = mkIf cfg.enable {
    systemd.services.nixlab-host-baseline = {
      description = "Collect host security baseline metrics";
      after = [ "network.target" ];

      serviceConfig = {
        Type = "oneshot";
        ExecStart = baselineScript;

        # Root is required to read the audit log and to run `sshd -T`; both are
        # unreadable by the node-exporter account. The sandbox below limits
        # the unit to writing the textfile directory.
        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        ReadWritePaths = [ textfileDirectory ];
        ProtectHome = true;
        PrivateDevices = true;
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectControlGroups = true;
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
          "AF_NETLINK"
          # systemctl reaches the system manager over its local socket.
          "AF_UNIX"
        ];
        LockPersonality = true;
      };
    };

    systemd.timers.nixlab-host-baseline = {
      description = "Collect host security baseline metrics every 15 minutes";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = "2min";
        OnUnitActiveSec = "15min";
        AccuracySec = "1min";
        Persistent = true;
      };
    };
  };
}
