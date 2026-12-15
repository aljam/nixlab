# Disk health

Hosts that enable `modules.features.disk-health` (`r730`, `r730xd`, `r820`) run a timer that writes `disk_health_*` metrics (SMART status, ZFS pool state and scrub errors) to the node exporter textfile directory. With `autoDiscover = true` it adds the devices found by `smartctl --scan-open`. The module defines the alerts `DiskSmartFailure`, `ZfsPoolDegraded` and `ZfsDataErrors`. `smartd` is also enabled. The Prometheus smartctl exporter is not enabled on any host, so the `SmartHealthFailed`, `DiskTemperature*` and sector alerts in `prometheus-rules.yml`, which query `smartctl_device_*` metrics, have no data.

## Check a device

```bash
sudo smartctl -a /dev/sda
sudo smartctl -a /dev/nvme0
```

Focus on overall SMART health, reallocated sector count, current pending sector count, media and wear indicators, and temperature.

## Respond to alerts

| Alert | First response |
|---|---|
| `DiskSmartFailure` (module alert; `SmartHealthFailed` in `prometheus-rules.yml` has no data) | Confirm backups are current, identify the affected device, avoid writing new important data to it, and schedule replacement. |
| `DiskTemperatureHigh` | Check fans, airflow, dust, and drive spacing. Confirm the temperature falls after corrective action. |
| `DiskTemperatureCritical` | Treat cooling as an immediate issue. Shut down nonessential load if necessary and inspect fans or airflow. |
| `DiskReallocatedSectors` | Record the count and watch its trend. A rising count means plan replacement. |
| `DiskPendingSectors` | Run a non-destructive SMART test, verify backups, and replace the drive if pending sectors persist or increase. |

## Non-destructive test

For SATA/SAS disks:

```bash
sudo smartctl -t short /dev/sda
sudo smartctl -a /dev/sda
```

For NVMe devices:

```bash
sudo smartctl -a /dev/nvme0
```

Do not run destructive tests on a disk containing needed data. Before physically replacing a disk, confirm pool redundancy, current backups, and the replacement disk's compatibility.