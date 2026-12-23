# oryx

System76 laptop with NVIDIA Optimus. Portable workstation and gaming machine. It shares the desktop stack with [navi](navi.md); this page lists only the differences.

- [Summary](#summary)
- [Composition](#composition)
- [Power and thermal management](#power-and-thermal-management)
- [Network exposure](#network-exposure)
- [Secrets](#secrets)
- [Build and deploy](#build-and-deploy)
- [Health checks and logs](#health-checks-and-logs)
- [Common failure modes](#common-failure-modes)
- [Observations and open questions](#observations-and-open-questions)

## Summary

| Item | Value |
|---|---|
| Role | `desktop-node` plus `hardware/system76-laptop` plus `nixos-hardware.system76` |
| Hardware | System76 Oryx Pro `oryp11`, Intel CPU (`kvm-intel`, microcode updates), NVIDIA discrete GPU in PRIME sync mode, 1920x1200 panel, System76 Open Firmware, UEFI with Lanzaboote Secure Boot (`modules/features/secure-boot.nix`; the firmware step is manual, see [`secure-boot.md`](../runbooks/secure-boot.md#oryx)). GRUB from `modules/features/boot.nix` is forced off |
| Disks | Btrfs mounts, a vfat boot partition and a swap device in `hosts/oryx/hardware-configuration.nix`. There is no `disko-config.nix` |
| Entry point | `hosts/oryx/configuration.nix` |
| Deploy | Local `sudo nixos-rebuild switch --flake .#oryx`. Not in `deployHosts` |

## Composition

Imports `hardware-configuration.nix`, `gaming.nix`, `modules/roles/desktop-node.nix`, `modules/hardware/system76-laptop.nix`, `modules/features/usbguard.nix`, `power-profiles` and `users/aljam/modules/features/deploy-keychain.nix`. The flake adds `desktopModules` and `nixos-hardware.nixosModules.system76`. USBGuard usage is in [`USBGUARD.md`](../USBGUARD.md).

Differences from `navi`:

| Setting | oryx | Source |
|---|---|---|
| GPU stack | NVIDIA proprietary driver (`open = false`), `modesetting`, PRIME sync with Intel and NVIDIA bus IDs, `nouveau` blacklisted, `nvidia-drm.modeset=1`, preserved video memory | `modules/hardware/system76-laptop.nix` |
| Vendor tooling | `hardware.system76` kernel modules, firmware daemon and power daemon; `system76-scheduler`. `services.fwupd` now comes from `desktop-node.nix`, shared with navi | same |
| CPU governor | `performance` | same |
| Thermal | `thermald` forced on in `hosts/oryx/gaming.nix` | `lib.mkForce true` |
| Shader cache | `__GL_SHADER_DISK_CACHE_SIZE` set to 10 GiB | `hosts/oryx/gaming.nix` |
| USBGuard | Enabled. Devices present at boot are allowed; devices plugged in later are blocked until allowed | `modules/features/usbguard.nix` |
| No AMD tuning, no `huggingface-cli` | | |

## Power and thermal management

`system76-laptop.nix` disables `services.power-profiles-daemon`, but `hosts/oryx/configuration.nix` forces it back on with `lib.mkForce true` while `hardware.system76.power-daemon` is also enabled. Two power managers run side by side. This is an open question: it may be intended (the `power-profiles` feature wraps `powerprofilesctl`), but the repository does not say how the two interact. See [KG-10](../KNOWN-GAPS.md#kg-10-two-power-managers-on-oryx).

Sleep and lid: the repository sets no lid or sleep policy, so `systemd-logind` keeps its defaults (suspend on lid close; not checked on the host). Hibernation is not configured: there is no resume device, and swap is a plain partition on an unencrypted disk ([KG-38](../KNOWN-GAPS.md#kg-38-desktop-disks-are-not-encrypted)). Wake-on-LAN is not configured and nothing in the repository needs it.

## Network exposure

Identical to [navi](navi.md#network-exposure): iptables firewall, Steam ports, SSH, Sunshine ports (from `192.168.1.0/24` and `100.64.0.0/10` only), Syncthing ports from the same sources, and Tailscale-only node exporter exposure. As a laptop, `oryx` also joins untrusted networks. The Steam and SSH ports are open on every non-trusted interface, so on a foreign network they are reachable by that network. Recommendation: confirm that this is acceptable or restrict them per interface. This is a recommendation, not a repository fact.

## Secrets

Same declared secrets as [navi](navi.md#secrets). `.sops.yaml` lists `oryx` for `common`, `nas` and `backups`.

## Build and deploy

```bash
nix build .#nixosConfigurations.oryx.config.system.build.toplevel --no-link
sudo nixos-rebuild test --flake .#oryx      # activates without changing the boot default
sudo nixos-rebuild switch --flake .#oryx    # CHANGES THE RUNNING SYSTEM
```

NVIDIA kernel module changes apply after a reboot. Reboot after a driver or kernel update rather than relying on live activation.

## Health checks and logs

```bash
systemctl --failed
nvidia-smi
systemctl status system76-power power-profiles-daemon thermald
powerprofilesctl get
journalctl -k | grep -i nvidia
journalctl -u nixos-upgrade.service --since -2d
```

## Common failure modes

| Symptom | Likely cause | Check |
|---|---|---|
| Black screen after an update | NVIDIA module and kernel mismatch | Boot the previous generation from the systemd-boot menu; `journalctl -b -1 -k | grep -i nvidia` |
| External displays not working | PRIME sync mode and the HDMI/DP wiring | `nvidia-smi`; `xrandr` or `hyprctl monitors` |
| USB stick or phone does nothing after plug-in | USBGuard blocked a device inserted after boot | `usbguard list-devices`; [`USBGUARD.md`](../USBGUARD.md) |
| Fans or CPU speed behave unexpectedly | Two power managers | `powerprofilesctl`, `system76-power profile` |
| Monitoring shows `oryx` down | Laptop asleep or off the Tailscale network | `tailscale status` |

For NAS, backup, OpenCode and upgrade failures see [navi](navi.md#common-failure-modes).

## Observations and open questions

- Merged [#922](https://github.com/aljam/nixlab/pull/922) removed the Qwen provider; merged [#1136](https://github.com/aljam/nixlab/pull/1136) added the `qwen-local` provider back (same as navi). `host-baseline` does not run here either.
- `nix.settings.extra-sandbox-paths = [ "/dev/kvm" ]` is repeated in `navi` and `oryx` instead of living in `desktop-node.nix`. Both desktops also repeat the `deploy-keychain` import.
