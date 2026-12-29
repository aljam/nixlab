# oryx

System76 laptop for portable work and gaming. It shares its setup with `navi`, so [network exposure](navi.md#network-exposure), [secrets](navi.md#secrets) and [common failures](navi.md#common-failure-modes) are described there. This page covers the differences.

## At a glance

| Item | Value |
|---|---|
| Configuration | `hosts/oryx/configuration.nix`, `gaming.nix`, `modules/hardware/system76-laptop.nix` |
| Hardware | System76 Oryx Pro (`oryp11`), Intel CPU, NVIDIA GPU, 1920x1200 panel |
| Disks | Btrfs, not managed by disko, not encrypted ([KG-38](../KNOWN-GAPS.md#kg-38-desktop-disks-are-not-encrypted)) |
| Rebuild | `just switch`, on the machine |

Only on `oryx`:

- Proprietary NVIDIA driver in PRIME sync mode, so the NVIDIA GPU drives the display.
- System76 kernel modules, firmware daemon and scheduler.
- [USBGuard](../USBGUARD.md): USB devices plugged in after boot are blocked unless the allowlist in `configuration.nix` names them.
- A random Wi-Fi MAC address, because it joins networks you do not control.
- Its own Secure Boot steps ([runbook](../runbooks/secure-boot.md#oryx)).

## Power and thermal management

`system76-power` is the only power manager; `power-profiles-daemon` is forced off. GameMode switches to the `performance` profile while a game runs and back to `balanced` after. `thermald` handles Intel thermal limits, and the CPU governor is `performance`.

No lid, sleep or hibernation policy is set, so the `systemd-logind` defaults apply.

## Health checks

```bash
systemctl --failed
nvidia-smi
system76-power profile
usbguard list-devices
```

## Common failure modes

| Symptom | Likely cause | Check |
|---|---|---|
| Black screen after an update | NVIDIA driver and kernel mismatch | Boot an older generation, then `journalctl -b -1 -k \| grep -i nvidia` |
| NVIDIA errors right after a rebuild | The new driver needs a reboot | Reboot |
| A USB device does nothing | USBGuard blocked it | `usbguard list-devices`, then [USBGuard](../USBGUARD.md) |
| Monitoring shows it down | Asleep or off Tailscale | `tailscale status` |
