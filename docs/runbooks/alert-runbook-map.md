# Alert runbook map

Use this map to choose the initial response path for a Prometheus alert. It covers alerts defined by the repository’s Prometheus, drift, and host-baseline rule files.

An alert is a detection signal, not a diagnosis. Confirm the affected host, service, revision, credentials, and logs before taking recovery action.

## Response principles

- Treat critical alerts as immediate operational priorities.
- Treat warnings as investigation and planning signals unless they indicate an active security boundary change.
- Do not clear an alert until its underlying condition is verified as resolved.
- If monitoring itself is unavailable, use direct checks and follow `docs/runbooks/monitoring-outage.md`.
- If unauthorized configuration, listener, firewall, or deployment activity is suspected, follow `docs/runbooks/host-compromise-recovery.md`.

## Host and capacity

| Alert | Severity | Initial response |
|---|---:|---|
| `NodeDown` | critical | Follow `docs/runbooks/monitoring-outage.md`; verify host reachability and node-exporter directly. |
| `FilesystemAlmostFull` | warning | Investigate capacity growth, remove unnecessary data, and plan expansion before the filesystem becomes critical. |
| `FilesystemFull` | critical | Protect data, identify growth, free capacity or expand storage, and verify service health. |
| `SystemdUnitFailed` | warning | Identify the failed unit and follow its service-specific recovery procedure. |
| `FailedSystemUnits` | warning | Identify failed system units and follow their service-specific recovery procedures. |
| `HostMemoryPressure` | warning | Identify memory consumers, check for leaks or unexpected processes, and plan capacity or service changes. |

## Backups

| Alert | Severity | Initial response |
|---|---:|---|
| `ResticBackupFailed` | critical | Inspect the backup unit journal, repository availability, credentials, and lock state; preserve evidence before changing repository state. |
| `ResticBackupStale` | warning | Verify the last successful backup, repository integrity, schedule, and whether the backup host or repository is reachable. |
| `ResticVerificationStale` | warning | Check the `restic-verify-<job>` timer and journal on the host; see [Backup assurance](backup-assurance.md). |
| `ResticRestoreTestStale` | warning | Check the `restic-restore-test-<job>` timer and journal on the host; see [Backup assurance](backup-assurance.md). |

## Disk health

Note: the rows below name the `prometheus-rules.yml` SMART alerts, which have no data because the smartctl exporter is not enabled. The alerts the `disk-health` module defines are `DiskSmartFailure`, `ZfsPoolDegraded` and `ZfsDataErrors` ([Disk health](../DISK-HEALTH.md)).

| Alert | Severity | Initial response |
|---|---:|---|
| `SmartHealthFailed` | critical | Stop using the affected device for new data, verify backups and pool redundancy, and plan replacement. |
| `DiskTemperatureHigh` | warning | Check airflow, fans, drive placement, and workload; monitor the temperature trend. |
| `DiskTemperatureCritical` | critical | Investigate cooling immediately; reduce avoidable load and protect data while investigating. |
| `DiskReallocatedSectors` | warning | Monitor the trend, run non-destructive diagnostics where appropriate, and plan replacement if degradation continues. |
| `DiskPendingSectors` | warning | Run non-destructive diagnostics, monitor the trend, and prepare for replacement if pending sectors do not clear. |

## UPS

Procedures: [UPS runbook](ups.md).

| Alert | Severity | Initial response |
|---|---:|---|
| `UpsOnBattery` | warning | Confirm the outage, check `battery.runtime` on r820 and, if it will outlast the UPS, shut non-essential hosts down by hand. |
| `UpsLowBattery` | critical | NUT is shutting the servers down (r730 and r730xd first, r820 last). After power returns, check that every host booted. |
| `UpsReplaceBattery` | warning | Plan a battery replacement; runtime estimates are optimistic until then. |
| `UpsUnreachable` | critical | On r820 check `systemctl status upsd upsdrv prometheus-nut-exporter` and the USB cable (`lsusb`). Power cuts will not shut the servers down until fixed. |

## Upgrades

Procedures: [Upgrade rollback runbook](upgrade-rollback.md).

| Alert | Severity | Initial response |
|---|---:|---|
| `UpgradeCheckFailed` | warning | Read `journalctl -u nixlab-upgrade-healthcheck` on the host and `sudo nixlab-upgrade-rollback status`. If a bad revision is marked, the host is back on its previous system and skips that revision; fix or revert `main`. Without a mark, nothing could be rolled back and the host runs the new system: investigate the listed units. |

## Public services

| Alert | Severity | Initial response |
|---|---:|---|
| `PublicEndpointDown` | critical | Check pfSense HAProxy, DNS, certificate renewal, and the backend service; follow the relevant public-service recovery procedure. |
| `PublicCertificateExpiringSoon` | warning | Verify automated certificate renewal and ensure the replacement certificate will deploy before expiry. |
| `PublicCertificateExpiringCritical` | critical | Renew and deploy the certificate immediately; verify the public endpoint and TLS chain afterward. |

## Matrix

| Alert | Severity | Initial response |
|---|---:|---|
| `MatrixClientAPIUnreachable` | critical | Check the Matrix service, reverse proxy, DNS, TLS, and client API endpoint. |
| `MatrixFederationAPIUnreachable` | critical | Check the Matrix server, federation endpoint, DNS, TLS, and upstream network access. |
| `MatrixRTCUnreachable` | critical | Check MatrixRTC, its frontend, reverse proxy, DNS, TLS, and dependent services. |

## PostgreSQL

| Alert | Severity | Initial response |
|---|---:|---|
| `PostgreSQLUnreachable` | critical | Check PostgreSQL service status, network reachability, firewall policy, and host health. |
| `PostgreSQLTLSVerificationFailed` | critical | Check the PostgreSQL TLS certificate, certificate chain, service configuration, and client verification path. |
| `PostgreSQLCertificateExpiringSoon` | warning | Verify automated certificate renewal and ensure the replacement certificate will deploy before expiry. |
| `PostgreSQLCertificateExpiringCritical` | critical | Renew and deploy the PostgreSQL certificate immediately; verify TLS afterward. |

## Media stack

Use [docs/runbooks/media-stack-recovery.md](media-stack-recovery.md) when a media-stack service fails or an integration between its components fails.

| Alert or condition | Initial response |
|---|---|
| `SystemdUnitFailed` affecting qBittorrent, Radarr, Sonarr, Lidarr, Bazarr, Prowlarr, Seerr, Shoko, Jellyfin, Autobrr, or Recyclarr | Identify the failed unit, then follow the media-stack recovery matrix. |
| `CriticalServiceFailed` affecting a media-stack service | Identify the failed critical unit, then follow the media-stack recovery matrix. |
| qBittorrent download-path, storage, or swarm-connectivity failure | Verify the media mount, qBittorrent state, and TCP/UDP port 6881; follow the media-stack recovery matrix. |
| Radarr, Sonarr, Lidarr, Bazarr, Prowlarr, Seerr, or Autobrr integration failure | Verify the upstream dependency and API credentials; follow the media-stack recovery matrix. |
| Recyclarr synchronization failure | Verify Radarr availability and the SOPS-managed `radarr_api_key`; follow the media-stack recovery matrix. |

## Drift and security

| Alert | Severity | Initial response |
|---|---:|---|
| `NixOSRevisionDrift` | warning | Identify the deployed and expected revisions; reconcile the host with an authorized revision. |
| `DeploymentStale` | warning | The active generation is older than 7 days. Check `systemctl status nixos-upgrade.timer` and `journalctl -u nixos-upgrade.service` on the host. |
| `DeploymentVeryStale` | critical | The active generation is older than 30 days. Treat the nightly upgrade as broken: find why `nixos-upgrade.service` does not complete, or deploy with `nix run .#deploy`. |
| `CriticalServiceFailed` | critical | Identify the failed critical unit and follow its service-specific recovery procedure. |
| `UnexpectedListeningSocket` | warning | Identify the process and port; determine whether it is authorized and assess its exposure. |
| `FirewallRulesetChanged` | warning | Determine whether the change came from a reviewed deployment; otherwise investigate unauthorized change. |
| `NftablesRulesetDrift` | warning | Determine whether the change came from a reviewed deployment; otherwise investigate unauthorized change. |
| `ListeningTCPSocketsIncreased` | warning | Identify newly listening services and determine whether they are authorized and intentionally exposed. |
| `DeploymentRevisionUnknown` | critical | Freeze deployment activity, identify the running revision, and follow `docs/runbooks/host-compromise-recovery.md` if unauthorized change is suspected. |

## Security escalation

Route an alert to `docs/runbooks/host-compromise-recovery.md` when any of the following cannot be attributed to an authorized deployment:

- Configuration revision drift.
- Unknown or dirty deployment revision.
- Unexpected listening socket.
- Firewall or nftables ruleset change.
- Unexpected increase in listening TCP sockets.

Preserve evidence before rebuilding or replacing the host. Do not assume that a reverted configuration removes the need to investigate credentials, secrets, or persistence.

## Related documentation

- [Media-stack recovery matrix](media-stack-recovery.md)
- `docs/runbooks/incident-severity.md`
- `docs/runbooks/monitoring-outage.md`
- `docs/runbooks/host-compromise-recovery.md`
- `docs/runbooks/sops-secret-compromise.md`
- `docs/MONITORING.md`
- `docs/audits/incident-response-recovery.md`
