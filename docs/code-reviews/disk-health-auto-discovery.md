# Disk health auto-discovery

## Goal

Ensure SMART coverage does not depend on maintaining an explicit device list
for every disk. This is particularly important for `r730xd`, whose 24-bay
backplane previously had only one monitored device.

## Change

Add `modules.features.disk-health.autoDiscover`.

When enabled, the disk-health exporter merges explicitly configured devices
with devices reported by:

```bash
smartctl --scan-open --json
```

The exporter deduplicates the resulting device/type pairs before querying
SMART health.

## Legacy RAID

On Linux, `smartctl --scan-open` can expose physical disks behind a MegaRAID
controller as entries such as:

```text
/dev/bus/0 -d megaraid,0
```

The exporter preserves the reported device type and passes it to `smartctl`
with `-d`, so MegaRAID disks are monitored through the controller when the
controller supports SMART pass-through.

## Self-tests

SMART short self-tests remain limited to explicitly configured devices. This
prevents a newly discovered 24-drive backplane from launching a large number
of self-tests simultaneously.

## Host changes

- `r730`: enable discovery; retain its eight explicit devices.
- `r730xd`: enable discovery; retain its existing explicit device.
- `r820`: import and enable disk-health with discovery; no explicit devices
  are required initially.

## Risk

Medium. Discovery depends on the RAID controller exposing physical disks to
`smartctl`. If a controller does not support pass-through, its physical disks
will not appear in the scan; ZFS pool monitoring remains available for ZFS
hosts.

## Verification

- `nix flake check`
- Build r730, r730xd, and r820
- Run `smartctl --scan-open --json` on each host
- Confirm the exporter emits `disk_health_smart_status` for every expected
  physical disk
- Confirm no duplicate device metrics
- Confirm that `smartd-selftest` still uses only explicitly configured devices
