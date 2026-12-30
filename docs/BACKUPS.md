# Backups

What is backed up, where it is stored, how it is verified and how to restore it.

Key fact: every Restic repository is on the host it protects. Nothing is copied off-host on `main` ([KG-04](KNOWN-GAPS.md#kg-04-all-restic-repositories-are-local-to-the-host-they-protect)). A single-host failure, ransomware or an operator mistake can destroy data and backup together.

## Contents

- [Backup layers](#backup-layers)
- [What is backed up](#what-is-backed-up)
- [ZFS snapshots with Sanoid](#zfs-snapshots-with-sanoid)
- [Verification](#verification)
- [Credentials](#credentials)
- [What is not backed up](#what-is-not-backed-up)
- [Restoring data](#restoring-data)
- [Before replacing hardware](#before-replacing-hardware)
- [Gaps](#gaps)

## Backup layers

| Layer | Tool | Where | Purpose |
|---|---|---|---|
| File and database backups | Restic through `modules/features/restic-backup.nix` | Local repository `/var/lib/restic-backup/repo` on each host | Point-in-time restore of selected paths and PostgreSQL dumps |
| ZFS snapshots | Sanoid through `modules/features/sanoid.nix` | Same pool as the data | Quick local rollback. Not a backup against pool loss |
| Off-host replication | `modules/features/restic-replication.nix` | Not enabled on any host | Would copy repositories elsewhere. Merged [#929](https://github.com/aljam/nixlab/pull/929) repaired its scripts and timer delays and kept it disabled |
| Rebuild from Git | The flake | GitHub | Recreates configuration, not data. Secrets are encrypted in the repository ([Secrets](SECRETS.md)) |
| Service recovery | Runbooks | `docs/runbooks/` | Procedures ([Recovery](RECOVERY.md)) |

## What is backed up

| Host | Job | Source | Schedule | Notes |
|---|---|---|---|---|
| `r730xd` | `peertube-media` | `/var/lib/peertube/storage` | 02:00, up to 15 minutes late | |
| `r730xd` | `matrix-media` | `/var/lib/matrix-synapse` | 02:30, up to 15 minutes late | |
| `r730xd` | `vaultwarden-data` | `/var/lib/vaultwarden` | 02:30, up to 15 minutes late | Password vault data |
| `r730xd` | `minecraft-data` | `/var/lib/minecraft` | 02:30, up to 15 minutes late | |
| `r730xd` | `immich` | `/mnt/media/immich` | 03:00, up to 15 minutes late | Thumbnails and encoded video excluded |
| `r730xd` | `syncthing` | `/mnt/media/syncthing` | 03:15, up to 15 minutes late | Hub folder data and Syncthing keys |
| `r730xd` | `paperless` | `/mnt/media/paperless` | 03:30, up to 15 minutes late | Documents, SQLite data, and Paperless exporter output |
| `r730xd` | `miniflux` | `pg_dump --format=custom` of the local `miniflux` database, written to `/var/lib/restic-backup/miniflux/miniflux.dump`, then backed up | 03:45, up to 15 minutes late | Immich dumps stay in the `immich` job; this job dumps only `miniflux` |
| `r730xd` | `uptime-kuma` | `/var/lib/private/uptime-kuma` | 03:45, up to 15 minutes late | Real DynamicUser state directory; `/var/lib/uptime-kuma` is a symlink |
| `r730xd` | `linkding` | `/var/lib/linkding` | 03:45, up to 15 minutes late | SQLite database, favicons, previews, and assets |
| `r820` | `postgresql` | `pg_dump --format=custom` of every database in `ensureDatabases`, written to `/var/lib/restic-backup/postgresql/<db>.dump`, then backed up | 03:30 daily (module default), up to 15 minutes late | Includes the Matrix and PeerTube databases ([`hosts/r820.md`](hosts/r820.md#backups)) |
| `r820` | `forgejo` | `/var/lib/forgejo/dump`, a nightly `forgejo dump` (01:30) of the GitHub mirror's database and repositories, kept three days on disk | 02:15 daily, up to 10 minutes late | Own repository `/var/lib/restic-backup/forgejo-repo` ([runbook](runbooks/forgejo.md)) |
| `r820` | `kanidm` | `/var/lib/kanidm/backups`, Kanidm's own online backup (06:00 UTC, seven kept) | 02:45 daily, up to 10 minutes late | Own repository `/var/lib/restic-backup/kanidm-repo` ([runbook](runbooks/sso.md)) |
| `navi`, `oryx` | `home-directories` | `/home` | 03:30 (module default) | Defined in `modules/roles/desktop-node.nix`. Same-machine repository |

Retention for every job is the module default: 7 daily, 4 weekly and 6 monthly snapshots, with prune after backup. Source: [Modules](MODULES.md#modulesfeaturesrestic-backup). `r730xd` details are in [`hosts/r730xd.md`](hosts/r730xd.md#backups).

`r730` has no Restic job. Its ZFS pool is the only protection for the inference model data. Sanoid snapshots `r730pool/root`, `r730pool/nix` and `r730pool/home`.

## ZFS snapshots with Sanoid

`sanoid.nix` runs the snapshot check every 15 minutes and applies one template, `storage`: 24 hourly, 7 daily, 4 weekly and 3 monthly snapshots, no yearly, with autosnap and autoprune. The dataset list is the per-host option `modules.features.sanoid.datasets`: `r730pool/root`, `r730pool/nix` and `r730pool/home` on `r730`, and `mediapool/root` and `mediapool/media` on `r730xd`, all recursive. An assertion fails the build if Sanoid is disabled or if those datasets do not use the template. The module is imported through `storage-node`, which `r730` and `r730xd` use. The earlier statement that Sanoid provides replication was wrong: the module defines snapshots and pruning only.

Read-only checks on a host that runs it:

```bash
systemctl status sanoid.service sanoid.timer
zfs list -t snapshot -o name,creation -s creation | tail -n 20
```

## Verification

Each Restic job creates three timers and services (`restic-backup-<job>`, `restic-verify-<job>`, `restic-restore-test-<job>`):

| Unit | Default schedule | What it does |
|---|---|---|
| `restic-backup-<job>` | The job schedule | Backs up, applies retention |
| `restic-verify-<job>` | `Sun *-*-* 04:30:00` | `restic check`, reading 10 percent of data |
| `restic-restore-test-<job>` | `*-*-01 05:30:00` | Restores the newest snapshot of that job (`--path`) into a scratch directory and fails if an expected path is missing or contains no files |

Each job writes a metric file for the node-exporter textfile collector. Prometheus on `r730xd` evaluates `ResticBackupFailed`, `ResticBackupStale` (26 hours), `ResticVerificationStale` (8 days) and `ResticRestoreTestStale` (35 days) for every host. A failed verify or restore-test unit is reported by `SystemdUnitFailed` ([Monitoring](MONITORING.md)).

```bash
systemctl list-timers 'restic-*'
journalctl -u restic-backup-<job> -n 50 --no-pager
```

The repository also contains VM restore drills for the applications themselves (`*-restore-drill` checks). They use synthetic data and prove the procedure, not your backups ([Testing and CI](TESTING-AND-CI.md#restore-drills)). Perform a manual drill with [`runbooks/restic-restore-drill.md`](runbooks/restic-restore-drill.md) and [`runbooks/postgresql-restore-drill.md`](runbooks/postgresql-restore-drill.md). Both restore into an isolated environment, never into production.

## Credentials

The repository password is the SOPS secret `restic-backup-password` from `secrets/backups.yaml`, owned by the `restic-backup` user and group with mode `0400`. The backup, verify and restore-test services run as `root`. `backups.yaml` is decryptable by the desktops, `r730xd` and `r820` ([Secrets](SECRETS.md#who-can-decrypt-what)). A Restic repository cannot be opened without its password, so keep the SOPS recovery path tested ([Recovery drill](SECRETS.md#recovery-drill)).

## What is not backed up

- Jellyfin, the Servarr applications, Grafana, Loki, Prometheus and Alertmanager state on `r730xd`. They have restore drills but no Restic job. The media itself is on ZFS only.
- `r730` data, including inference model files.
- Anything outside the paths in the table.
- Nothing is off-site.

Whether this matches intent is an open question for the owner. This page records what the code does.

## Restoring data

Do not restore over live production state. Use an isolated directory or a disposable VM first.

```bash
# Read-only: list snapshots. Needs the repository password; see Credentials.
sudo -i
export RESTIC_REPOSITORY=/var/lib/restic-backup/repo
export RESTIC_PASSWORD_FILE=/run/secrets/restic-backup-password
restic snapshots
restic ls latest | head
```

Restoring is a state change that writes files. Restore to a scratch directory, inspect, then copy the pieces you need:

```bash
restic restore latest --target /var/tmp/restore-check --include <path>   # writes under /var/tmp/restore-check only
```

For PostgreSQL, restore from the custom-format `pg_dump` archive rather than a live data directory, following [`runbooks/postgresql-restore-drill.md`](runbooks/postgresql-restore-drill.md). For service state, stop the service, restore the data directory, then start it. For full host recovery, follow [Recovery](RECOVERY.md). Stack-specific procedures are in [`runbooks/media-stack-recovery.md`](runbooks/media-stack-recovery.md), [`runbooks/matrix-recovery-matrix.md`](runbooks/matrix-recovery-matrix.md) and [`runbooks/service-recovery-matrix.md`](runbooks/service-recovery-matrix.md).

## Before replacing hardware

1. Confirm the latest backups are fresh (`restic snapshots`, the Prometheus alerts) and copy the repository off the machine, because it is on the disks you are about to change.
2. Confirm ZFS pool redundancy and health ([Disk health](DISK-HEALTH.md)).
3. Confirm the replacement hardware is compatible.
4. Preserve or rotate the SOPS host key. A new host key means the host is no longer a recipient until `.sops.yaml` and the files are updated ([Secrets](SECRETS.md#replace-or-rebuild-a-host)).
5. After the restore, run the checks in [Deployment](DEPLOYMENT.md#verify) and the [system service checks](RUNBOOK.md#system-services).

## Gaps

| Gap | Reference |
|---|---|
| All repositories are on the protected host | [KG-04](KNOWN-GAPS.md#kg-04-all-restic-repositories-are-local-to-the-host-they-protect) |
| No inventory or schedule of secret rotation, including the Restic password | [KG-08](KNOWN-GAPS.md#kg-08-no-secret-rotation-schedule-or-inventory-of-record) |
