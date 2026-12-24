# Hosts

Five NixOS hosts are defined in `flake.nix`. This page is the inventory and the single description of what every host shares. Host-specific detail lives in one page per host.

- [Inventory](#inventory)
- [How to read a host](#how-to-read-a-host)
- [Shared stack on every host](#shared-stack-on-every-host)
- [Shared stack on every server](#shared-stack-on-every-server)
- [Shared stack on every desktop](#shared-stack-on-every-desktop)
- [Roles](#roles)
- [Addresses and names](#addresses-and-names)
- [Operating any host](#operating-any-host)
- [Status of unused or retired role modules](#status-of-unused-or-retired-role-modules)

## Inventory

Hardware descriptions come from module and file names (`modules/hardware/`, `hosts/*/disko-config.nix`) and code comments. They were not checked against the machines.

| Host | Type | Purpose | Roles and hardware modules | Deploy path | Detail |
|---|---|---|---|---|---|
| `navi` | Desktop, AMD GPU | Daily workstation, gaming, development | `desktop-node`, `hardware/navi-desktop` | Local rebuild; auto-upgrade | [navi](hosts/navi.md) |
| `oryx` | System76 laptop, NVIDIA PRIME | Portable workstation, gaming | `desktop-node`, `hardware/system76-laptop`, `nixos-hardware.system76` | Local rebuild; auto-upgrade | [oryx](hosts/oryx.md) |
| `r820` | Dell PowerEdge | PostgreSQL for Matrix Synapse and PeerTube; libvirt | `server-core`, `hardware/dell-poweredge` | `nix run .#deploy`; auto-upgrade | [r820](hosts/r820.md) |
| `r730` | Dell PowerEdge, 2 Tesla P40 | Qwen4 LLM inference (Inkling disabled); ZFS mirror pool | `server-core`, `storage-node`, `hardware/dell-poweredge`, disko | `nix run .#deploy`; auto-upgrade | [r730](hosts/r730.md) |
| `r730xd` | Dell PowerEdge, 24-bay | Media, apps, monitoring, logs, local backups | `server-core`, `media-node`, `storage-node`, `hardware/dell-poweredge`, disko | `nix run .#deploy`; auto-upgrade | [r730xd](hosts/r730xd.md) |

`nix run .#deploy` targets only the three servers (`deployHosts` in `flake.nix`). The deploy user exists on all five hosts, but the app does not offer the desktops.

## How to read a host

1. `flake.nix`: find the `mkHost` call and its `extraModules`.
2. `hosts/<host>/configuration.nix`: imports and host-specific settings.
3. The imported role (`modules/roles/*.nix`) and its feature modules (`modules/features/*.nix`).
4. `modules/roles/common.nix`: everything applied to all hosts.
5. `modules/features/sops.nix` and the feature that declares a secret, for credentials.
6. `tests/` and the registered checks in `flake.nix` for validation.

Inspect composed values without building:

```bash
nix eval .#nixosConfigurations.<host>.config.networking.proxyBackendPorts
nix eval .#nixosConfigurations.<host>.config.sops.secrets --apply builtins.attrNames
nix eval .#nixosConfigurations.<host>.config.systemd.services --apply builtins.attrNames
```

## Shared stack on every host

Defined once in `modules/roles/common.nix`, `commonModules` in `flake.nix` and `users/aljam/nixos.nix`. Host pages do not repeat this.

| Area | Behaviour | Module |
|---|---|---|
| Boot | GRUB with EFI, `nodev` device, 10 configurations kept, `systemd-boot` disabled. `navi` and `oryx` replace GRUB with Lanzaboote Secure Boot ([runbook](runbooks/secure-boot.md)) | `boot.nix`, `secure-boot.nix` |
| SSH | Key-only; `PermitRootLogin no`; `AllowGroups wheel` (plus `deploy`); no X11, TCP, agent or stream-local forwarding; `LogLevel VERBOSE` (logs key fingerprints); AEAD ciphers, SHA-2 encrypt-then-MAC, post-quantum hybrid key exchange; fail2ban (5 retries, 1 hour ban) | `ssh.nix` |
| Accounts | `users.mutableUsers = false`; `aljam` in `wheel` and `media`; hashed password from SOPS; `deploy` system user | `users/aljam/nixos.nix`, `deploy-user.nix` |
| Secrets | sops-nix, per-file recipients, mode `0400` enforced | `sops.nix`, [Secrets](SECRETS.md) |
| Binary caches | Five caches with paired public keys | `nix-cache.nix`, [Cachix](../CACHIX.md) |
| Garbage collection | Sunday 03:00, keep 4 generations and 14 days (desktops: 8 and 30 days) | `nix-gc/` |
| Auto-upgrade | `github:Aljam/nixlab/main`, 04:00 plus up to 30 minutes, no reboot, assertions prevent disabling | `automatic-updates.nix` |
| Journal shipping | Alloy to Loki on `r730xd`, plaintext HTTP, enabled by default | `log-agent.nix`, `common.nix` |
| Audit | Kernel audit, `auditd`, persistent journal | `audit-logging.nix` |
| Security policy | Assertions for secret owners, proxy ports, bind addresses, sudo | `security-policy.nix` |
| Locale | `America/Toronto`, `en_CA.UTF-8`; `system.stateVersion` default `26.05` | `common.nix` |
| Tools | `git vim curl wget jq ripgrep fd htop btop` | `common.nix` |

## Shared stack on every server

Defined in `modules/roles/server-core.nix` (`r820`, `r730`, `r730xd`).

| Area | Behaviour |
|---|---|
| Addressing | Static IPv4 on `eno1` (`/24`) from `networking.fleet.<host>.ip`; default gateway and DNS server are the proxy host (`networking.fleet.proxy.ip`); NetworkManager off; IPv6 off |
| Firewall | `networking.nftables.enable = true`. Rules are added to the `input-allow` chain of `inet nixos-fw` through `networking.firewall.extraInputRules` |
| Reverse-proxy rules | `reverse-proxy-backends.nix` accepts the proxy address on each `networking.proxyBackendPorts` and the monitoring server on the node exporter (9100) and smartctl exporter ports |
| Metrics | `node-exporter.nix`: textfile collector at `/var/lib/node-exporter/textfile`. `disk-health.nix`: SMART and ZFS metrics, and `smartd` |
| Containers | Podman, without Docker compatibility and without the Docker socket |
| Virtualisation | `libvirt.nix`: `libvirtd` with swtpm is enabled whenever the module is imported, and `aljam` joins the `libvirtd` group. On servers only `r820` imports it; the desktops import it through `desktop-node` |
| Hardware | `dell-poweredge.nix`: `dell-fans` service driving fan speed over IPMI |
| Tools | `lsof tcpdump wireguard-tools mkcert` |

## Shared stack on every desktop

Defined in `modules/roles/desktop-node.nix` plus `desktopModules` in `flake.nix` (`navi`, `oryx`).

| Area | Behaviour |
|---|---|
| Kernel and scheduler | CachyOS kernel (`linuxPackages-cachyos-latest`), `scx_lavd` |
| Desktop | Hyprland, Plasma (via Plasma Manager), PipeWire audio, Bluetooth, Flatpak, XDG portals, `poweralertd` battery notifications |
| Firewall backend | Default NixOS iptables firewall. `networking.nftables` is not enabled, so `extraInputRules` is ignored on desktops |
| Network | NetworkManager; Tailscale with `useRoutingFeatures = "both"` and `--accept-routes=true`; `kdeconnect` |
| Storage | CIFS mount of the NAS share at `/mnt/share` (`nas-mount.nix`, credentials from the `nas-credentials` secret, `noperm`) |
| Backups | Restic job `home-directories` for `/home` to a local repository on the same machine; `backup-assurance` metrics |
| Monitoring | Node exporter scraped over Tailscale; `tailscale-health`; `smartd` |
| Hardware keys | `yubikey.nix` |
| Firmware and controls | `services.fwupd` (LVFS firmware updates), `brightnessctl`, `playerctl` |
| Other | VirtualBox, Packet Tracer, Gen1Recomp, Gen2Recomped, Pokémon XD PC port, OpenCode secret (`opencode-secret.nix`), libvirt GUI, developer tools, Syncthing ([`syncthing.md`](syncthing.md)) |
| Policy | `security-policy.nix` asserts that gaming software is never enabled on a `roles.server` host |

## Roles

| Role file | Responsibility | Used by |
|---|---|---|
| `modules/roles/common.nix` | Fleet baseline | All |
| `modules/roles/server-core.nix` | Server baseline | `r820`, `r730`, `r730xd` |
| `modules/roles/desktop-node.nix` | Desktop composition | `navi`, `oryx` |
| `modules/roles/media-node.nix` | Media and application bundle | `r730xd` |
| `modules/roles/storage-node.nix` | `zfs-base` and `sanoid` | `r730`, `r730xd` |

Services whose modules have no `enable` option are active as soon as the module is imported: `grafana`, `matrix-synapse`, `matrix-rtc`, `autobrr`, `prometheus-server` and `prometheus-alerts`. Importing `media-node.nix` therefore turns on Grafana, Synapse and the other services listed in [`r730xd`](hosts/r730xd.md). See [Modules](MODULES.md#enablement-patterns).

## Addresses and names

Addresses are not repeated in documentation. The single source is `modules/features/networking-options.nix`:

```bash
nix eval --json .#nixosConfigurations.r730xd.config.networking.fleet
nix eval .#nixosConfigurations.r730xd.config.networking.monitoringServer
nix eval --json .#nixosConfigurations.r730xd.config.networking.domains
```

Facts about the model:

- `proxy` (pfSense, running HAProxy) and `nas` are fleet entries but not NixOS hosts.
- Desktop entries carry two addresses, `ip` and `lanIp`. Prometheus scrapes the desktops on `ip`. The monitoring path to desktops is documented in [`monitoring-tailscale-nat.md`](monitoring-tailscale-nat.md).
- ZFS pool names per host are in `fleet.<host>.zpool`.
- DNS records and any DHCP reservations live on pfSense and are not represented in this repository. Servers configure their address statically in NixOS.

## Operating any host

| Task | Command |
|---|---|
| Build without activating | `nix build .#nixosConfigurations.<host>.config.system.build.toplevel --no-link` |
| Deploy a server | `nix run .#deploy -- <host>` ([Deployment](DEPLOYMENT.md)) |
| Rebuild a desktop | `sudo nixos-rebuild switch --flake .#<host>` on that desktop. This changes the running system |
| Failed units | `systemctl --failed` |
| Last auto-upgrade | `systemctl status nixos-upgrade.service` and `journalctl -u nixos-upgrade.service -n 100` |
| Running revision | `nixos-version --configuration-revision` |
| Firewall (servers) | `sudo nft list chain inet nixos-fw input-allow` |
| Firewall (desktops) | `sudo iptables -S nixos-fw` |

More: [Troubleshooting](TROUBLESHOOTING.md) and [`runbooks/alert-runbook-map.md`](runbooks/alert-runbook-map.md) (`runbooks/README.md` is a placeholder).

## Status of unused or retired role modules

Observations only. Merged [#933](https://github.com/aljam/nixlab/pull/933) removed the unused `mail-node.nix` and `ai-node.nix` roles and `docs/MAIL.md`, and merged [#934](https://github.com/aljam/nixlab/pull/934) removed the unused `nix-builder.nix` module. No host imported it, and the older documentation that called `r730` a remote builder was corrected. `host-baseline` is imported and enabled by `server-core` (merged [#927](https://github.com/aljam/nixlab/pull/927) and [#928](https://github.com/aljam/nixlab/pull/928)), so it runs on the three servers.
