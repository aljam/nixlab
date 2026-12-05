# Storage capacity

## Applies to

`FilesystemAlmostFull` (warning) and `FilesystemFull` (critical).

## Check

Read-only:

```console
df -h
sudo du -xh --max-depth=1 <mount> | sort -h | tail
zfs list -o name,used,avail,refer
zfs list -t snapshot -o name,used -s used | tail
```

Identify which filesystem is full and what is growing. ZFS pools degrade as they approach full, so act before they reach the limit.

## Respond

1. Protect data first. Do not delete anything you cannot restore.
2. Free space from regenerable data: Nix store ([Nix store hygiene](nix-store-hygiene.md)), journals, caches.
3. If snapshots hold the space, confirm they are not your only recovery point before destroying any. Sanoid prunes by its retention template.
4. If a Restic repository is the cause, remember it lives on the same disk as the data it protects; do not prune without checking the backup is otherwise healthy.
5. For a critical alert, verify service health afterwards, because full filesystems often leave services half-failed.
6. Plan expansion if growth is steady.

## Verify

Free space is back above the warning threshold, failed units are restarted and healthy, and the alert clears.

## Related

- [Backups](../BACKUPS.md)
- [Disk health](disk-health.md)
- [Alert runbook map](alert-runbook-map.md)
