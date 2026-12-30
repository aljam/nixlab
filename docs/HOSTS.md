# Hosts

The inventory, and the one description of what hosts share. Each host page lists only what is different.

- [Inventory](#inventory)
- [Shared stack on every host](#shared-stack-on-every-host)
- [Shared stack on every server](#shared-stack-on-every-server)
- [Shared stack on every desktop](#shared-stack-on-every-desktop)
- [Roles](#roles)
- [Addresses](#addresses)
- [Common commands](#common-commands)

## Inventory

| Host | Hardware | Purpose | Deploy |
|---|---|---|---|
| [`navi`](hosts/navi.md) | Desktop, AMD GPU | Daily work, development, gaming | Locally |
| [`oryx`](hosts/oryx.md) | System76 laptop, Intel and NVIDIA | Portable work and gaming | Locally |
| [`r820`](hosts/r820.md) | Dell PowerEdge | PostgreSQL, Forgejo, Kanidm, UPS primary | `nix run .#deploy` |
| [`r730`](hosts/r730.md) | Dell PowerEdge, two Tesla P40 | AI inference | `nix run .#deploy` |
| [`r730xd`](hosts/r730xd.md) | Dell PowerEdge, 24 disks, NVIDIA GPU | Media, apps, monitoring, logs | `nix run .#deploy` |

All five also upgrade themselves every night.

## Shared stack on every host

Set in `modules/roles/common.nix`.

| Area | Behaviour |
|---|---|
| Upgrades | From `main` at 04:00 plus up to 30 minutes, no reboot. An assertion stops you turning this off |
| Clean-up | Sundays at 03:00. Keeps 4 generations and 14 days (desktops: 8 and 30) |
| SSH | Keys only, no root login, only from `networking.sshAllowedSources`, with fail2ban |
| Accounts | Defined in the flake only. `aljam` is the administrator; `deploy` can run one command |
| Secrets | sops-nix, mode `0400` ([Secrets](SECRETS.md)) |
| Caches | Six binary caches ([Cachix](../CACHIX.md)) |
| Logs | Persistent journal and `auditd`. Alloy ships the journal to Loki |
| Reliability | Watchdog and out-of-memory protection ([runbook](runbooks/reliability.md)) |
| Boot | GRUB with EFI. The desktops use Lanzaboote instead |
| Locale | `America/Toronto`, `en_CA.UTF-8`, `stateVersion` 26.05 |

## Shared stack on every server

Set in `modules/roles/server-core.nix`.

| Area | Behaviour |
|---|---|
| Network | Static IPv4 on `eno1`, pfSense as gateway and DNS, IPv6 off |
| Firewall | nftables. Backend ports accept the gateway only; metrics accept the monitoring server only |
| Kernel | NixOS default kernel with hardening parameters and sysctls |
| Metrics | Node exporter, disk health and the host baseline collector |
| Containers | Podman, without the Docker socket |
| Bad upgrades | Rolled back automatically if a critical service fails ([runbook](runbooks/upgrade-rollback.md)) |
| Power | UPS module imported here; each server sets `enable`. `r820` is primary; the others default to secondary ([runbook](runbooks/ups.md)) |
| Fans | `dell-poweredge.nix` is imported here; `dell-fans` sets fan speed over IPMI |

## Shared stack on every desktop

Set in `modules/roles/desktop-node.nix`.

| Area | Behaviour |
|---|---|
| Boot | Lanzaboote Secure Boot, enabled by this role ([runbook](runbooks/secure-boot.md)) |
| Builds | Nix builds can use `/dev/kvm` inside the sandbox |
| Kernel | CachyOS kernel with the `scx_lavd` scheduler |
| Sessions | SDDM with Plasma (default), Hyprland and NaitreHUD |
| Firewall | iptables. No port is open to everyone; see [navi](hosts/navi.md#network-exposure) |
| Network | NetworkManager, Tailscale and KDE Connect |
| Storage | NAS share at `/mnt/share` |
| Backups | Restic copies `/home`, without Steam libraries, to the same machine at 03:30 |
| Apps | Steam, Sunshine, OpenCode, Syncthing, VirtualBox, libvirt, Packet Tracer, Talon, OpenDeck, Flatpak and AppImage |
| Devices | YubiKey, printing, Bluetooth and firmware updates |

`extraInputRules` is an nftables option, so it does nothing on the desktops.

## Roles

| Role | Used by | Adds |
|---|---|---|
| `common` | All | The fleet baseline |
| `server-core` | `r820`, `r730`, `r730xd` | The server baseline |
| `desktop-node` | `navi`, `oryx` | The desktop baseline |
| `media-node` | `r730xd` | Media, Matrix, radio, PeerTube and other apps |
| `storage-node` | `r730`, `r730xd` | ZFS scrubs and Sanoid snapshots |

Some modules have no `enable` option and start as soon as they are imported. See [Modules](MODULES.md#enablement-patterns).

## Addresses

Docs do not repeat addresses. Read them from the flake:

```bash
nix eval --json .#nixosConfigurations.r730xd.config.networking.fleet
nix eval --json .#nixosConfigurations.r730xd.config.networking.domains
```

`proxy` (pfSense) and `nas` are in the list but are not NixOS hosts. Desktops have a Tailscale `ip` and a `lanIp`.

## Common commands

| Task | Command |
|---|---|
| Build without activating | `just build <host>` |
| Failed units | `systemctl --failed` |
| Last nightly upgrade | `journalctl -u nixos-upgrade.service -n 100` |
| Running revision | `nixos-version --configuration-revision` |
| Server firewall | `sudo nft list chain inet nixos-fw input-allow` |
| Desktop firewall | `sudo iptables -S nixos-fw` |
