# Backup assurance

## Applies to

`ResticBackupFailed`, `ResticBackupStale`, `ResticVerificationStale` and `ResticRestoreTestStale`. For the last two, the units are `restic-verify-<job>` and `restic-restore-test-<job>`.

## Check

Read-only:

```console
systemctl list-timers 'restic-*'
journalctl -u restic-backup-<job> -n 50 --no-pager
sudo -i
export RESTIC_REPOSITORY=/var/lib/restic-backup/repo
export RESTIC_PASSWORD_FILE=/run/secrets/restic-backup-password
restic snapshots
```

Confirm the job exists on the host (`r730` has none), the last snapshot time, and whether the repository path is mounted and has free space.

## Respond

1. Preserve the journal output before changing repository state.
2. Failed job: fix the cause shown in the journal (credentials, free space, missing path), then start the unit once with `sudo systemctl start restic-backup-<job>.service`.
3. Stale job: confirm the timer is enabled and the host was powered on at the scheduled time.
4. Do not run `restic unlock` unless you have confirmed no backup process is running.

All repositories are on the host they protect ([KG-04](../KNOWN-GAPS.md#kg-04-all-restic-repositories-are-local-to-the-host-they-protect)), so a failing backup on a failing disk needs an external copy before any repair.

## Verify

A new snapshot appears in `restic snapshots`, the alert clears after the next Prometheus scrape, and the next `restic-verify-<job>` run succeeds.

## Related

- [Backups](../BACKUPS.md)
- [Restic restore drill](restic-restore-drill.md)
- [Alert runbook map](alert-runbook-map.md)
