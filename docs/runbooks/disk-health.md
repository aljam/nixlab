# Disk health

## Applies to

`SmartHealthFailed`, `DiskTemperatureHigh`, `DiskTemperatureCritical`, `DiskReallocatedSectors`, `DiskPendingSectors`.

Note: `SmartHealthFailed`, `DiskTemperatureHigh`, `DiskTemperatureCritical`, `DiskReallocatedSectors` and `DiskPendingSectors` query `smartctl_device_*` metrics from the Prometheus smartctl exporter, which is not enabled on any host, so they have no data. The SMART alert that does fire is `DiskSmartFailure` from `modules/features/disk-health.nix`, which also defines `ZfsPoolDegraded` and `ZfsDataErrors` ([Disk health](../DISK-HEALTH.md)).

## Check

Read-only:

```console
zpool status -v
smartctl -a /dev/disk/by-id/<disk-id>
```

Identify the disk by stable ID rather than `/dev/sdX`. On the MegaRAID-backed servers, SMART may need pass-through options; see [Disk health](../DISK-HEALTH.md) for what is exported. SMART covers only the disks listed or auto-discovered on the host, so a quiet alert does not prove every disk is healthy ([KG-07](../KNOWN-GAPS.md#kg-07-smart-coverage-is-one-of-24-disks-on-r730xd)).

## Respond

| Alert | Action |
|---|---|
| `SmartHealthFailed` | Treat the disk as failing. Confirm pool redundancy and a fresh backup before touching it, then plan replacement. |
| Temperature alerts | Check fans, airflow, and load. For critical temperature, reduce load first. |
| Reallocated or pending sectors | Monitor the trend, run only non-destructive diagnostics, and plan replacement if the count keeps growing. |

Do not run `zpool replace`, `zpool clear`, or offline a disk until redundancy is confirmed from `zpool status`.

## Verify

`zpool status` reports the pool healthy, the SMART metric returns to normal, and the alert clears.

## Related

- [Disk health](../DISK-HEALTH.md)
- [Backups](../BACKUPS.md#before-replacing-hardware)
- [Alert runbook map](alert-runbook-map.md)
