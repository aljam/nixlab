# navi

AMD desktop workstation. It is the daily development and gaming machine and the primary place where OpenCode runs. Desktop behaviour shared with `oryx` is in [Hosts](../HOSTS.md#shared-stack-on-every-desktop). This page lists only what is specific to `navi` and the desktop trust model.

- [Summary](#summary)
- [Composition](#composition)
- [Network exposure](#network-exposure)
- [Services and data](#services-and-data)
- [Secrets](#secrets)
- [Build and deploy](#build-and-deploy)
- [Health checks and logs](#health-checks-and-logs)
- [Common failure modes](#common-failure-modes)
- [Observations and open questions](#observations-and-open-questions)

## Summary

| Item | Value |
|---|---|
| Role | `desktop-node` plus `hardware/navi-desktop` |
| Hardware | AMD CPU with microcode updates enabled, AMD GPU (`programs.corectrl` is enabled), ultra-wide display, UEFI with Lanzaboote Secure Boot (`modules/features/secure-boot.nix`; enabling it in the firmware is a manual procedure, see [`secure-boot.md`](../runbooks/secure-boot.md)). GRUB from `modules/features/boot.nix` is forced off |
| Disks | Btrfs mounts plus a vfat boot partition and a swap device, declared in `hosts/navi/hardware-configuration.nix`. There is no `disko-config.nix` |
| Entry point | `hosts/navi/configuration.nix` |
| Deploy | Local `sudo nixos-rebuild switch --flake .#navi`. Not in `deployHosts` |
| Addresses | Tailscale address `fleet.navi.ip`, LAN address `fleet.navi.lanIp` |

## Composition

`hosts/navi/configuration.nix` imports `hardware-configuration.nix`, `gaming.nix`, `modules/roles/desktop-node.nix`, `modules/hardware/navi-desktop.nix`, `power-profiles`, `huggingface-cli` and `users/aljam/modules/features/deploy-keychain.nix`. The flake adds `desktopModules` (Flatpak, NUR, Plasma Manager for `aljam`, AppImage binfmt, the CachyOS kernel overlay and the `artcraft` overlay). Hyprland, OpenDeck, and Baloo portal compatibility come from `desktop-node.nix`.

Host-specific settings:

- `programs.corectrl.enable = true`: AMD GPU tuning GUI. CoreCtrl needs polkit access to change clocks. Which permissions that grants is not documented here.
- `modules.features.power-profiles.enable` and `services.power-profiles-daemon.enable`: the power profile switcher and its helper (`power-profiles` has an eval check, see [Testing and CI](../TESTING-AND-CI.md)).
- `modules.features.huggingfaceCli.enable`: installs `huggingface-hub`.
- `nix.settings.extra-sandbox-paths = [ "/dev/kvm" ]`: lets Nix builds that need KVM (NixOS VM tests) run locally.
- `modules/hardware/navi-desktop.nix`: GRUB graphics mode, `usb-storage` UAS disabled, `usb-storage.quirks=152d:0551:u` and `usbcore.autosuspend=-1`. These kernel parameters work around an external USB storage bridge. The device and the failure it addresses are not documented. Open question.
- `gaming.nix`: enables `modules.features.gaming-performance` and `modules.features.backup-assurance`.

## Network exposure

The desktops use the default iptables firewall. `networking.nftables` is not enabled, so `networking.firewall.extraInputRules` would be ignored. Merged [#931](https://github.com/aljam/nixlab/pull/931) removed the inert node exporter rule from this file and the `reverse-proxy-backends` import from `desktop-node`.

| Port | Service | Opened by | Notes |
|---|---|---|---|
| 22/tcp | SSH | `modules/features/ssh.nix` | Key-only |
| 27015, 27036, 27037, 27040/tcp | Steam | `programs.steam.remotePlay`, `dedicatedServer` and `localNetworkGameTransfers` with `openFirewall = true` in `modules/features/gaming.nix` | Open on every interface that is not trusted. The matching Steam UDP ports are opened too |
| 47984, 47989, 47990, 48010/tcp; 47998-48000, 48002, 48010/udp | Sunshine (Moonlight streaming) | `modules/features/gaming.nix`, source-restricted `extraCommands` | Only from `192.168.1.0/24` and `100.64.0.0/10` (`networking.sshAllowedSources`). First run: open `https://localhost:47990`, create the web UI username and password, then in Moonlight on the Steam Deck add the host, and enter the PIN Moonlight shows in the web UI under PIN |
| 9100/tcp | node exporter | Not in `allowedTCPPorts` | Reachable over `tailscale0` because tailscaled installs its own accepting rule in its `ts-input` chain. Recorded in a comment in `modules/roles/desktop-node.nix` |
| 22000/tcp+udp, 21027/udp | Syncthing | `modules/features/syncthing.nix`, source-restricted `extraCommands` | Only from `networking.sshAllowedSources`. GUI stays on `127.0.0.1:8384`. [`syncthing.md`](../syncthing.md) |

Tailscale runs with `useRoutingFeatures = "both"` and `--accept-routes=true`. `both` lets the node act as a subnet router or exit node when advertised, and enables IP forwarding. This repository does not advertise routes. Whether routes are advertised from the Tailscale admin side is unknown. Open question. The monitoring path from the server subnet to the desktops is in [`monitoring-tailscale-nat.md`](../monitoring-tailscale-nat.md).

## Services and data

| Area | Detail |
|---|---|
| Restic job `home-directories` | Backs up `/home` into `/var/lib/restic-backup/repo` on the same machine. This does not protect against disk or machine loss ([KG-04](../KNOWN-GAPS.md#kg-04-all-restic-repositories-are-local-to-the-host-they-protect)) |
| NAS mount | `/mnt/share` as CIFS from the NAS through `nas-mount.nix`, using the `nas-credentials` secret, `noperm` and no explicit SMB version |
| OpenCode | Configured by `users/aljam/modules/core/opencode.nix`. Reads API keys from `/run/secrets` at launch so they never enter the Nix store. Providers: Perplexity Agent API and two local providers, `inkling-local` (r730 port 8002) and `qwen-local` (r730 port 8003), which use plain HTTP to the r730 address ([r730](r730.md#network-exposure)). Only one model runs on r730 at a time, so pick the provider that matches the enabled model. Both have the response-header timeout disabled so long cold prompts are not cut off at 5 minutes |
| Deploy key | `deploy-keychain.nix` starts `keychain` for `~/.ssh/nixlab_deploy` in interactive fish shells. It is used to reach the servers with `nix run .#deploy` |
| Auto-upgrade | Daily from `github:Aljam/nixlab/main`, no reboot ([Updates](../UPDATES.md)) |
| Syncthing | Runs as `aljam`. GUI at `http://127.0.0.1:8384`. Obsidian vault at `/home/aljam/Documents/Obsidian`. [`syncthing.md`](../syncthing.md) |

## Secrets

| Secret | SOPS file | Path | Owner |
|---|---|---|---|
| `aljam_password` | `common.yaml` | default `sops-nix` path | used as `hashedPasswordFile` in `users/aljam/nixos.nix` |
| `perplexity_api_key`, `github_mcp_token`, `inkling_api_key` | `common.yaml` | `/run/secrets/<name>` | user `aljam`, mode 0400 |
| `nas-credentials` | `nas.yaml` | `sops-nix` default path | `root` |
| `restic-backup-password` | `backups.yaml` | `sops-nix` default path | `restic-backup` |

`common.yaml` is decryptable by every host, so the Perplexity, GitHub and Inkling keys can be decrypted by servers that do not use them ([KG-09](../KNOWN-GAPS.md#kg-09-sops-recipients-broader-than-declared-consumers)). The three keys are readable by the interactive user and therefore by every process of that user, including any agent tool that user runs. Treat them as user-level credentials with a limited blast radius, and scope the GitHub token and the Perplexity key accordingly. See [Secrets](../SECRETS.md#who-can-decrypt-what).

## Build and deploy

Run on the machine itself. Building only the system closure is safe:

```bash
nix build .#nixosConfigurations.navi.config.system.build.toplevel --no-link
```

Activate on the desktop (CHANGES THE RUNNING SYSTEM; a new signed unified image is written to `/boot/EFI/Linux`):

```bash
sudo nixos-rebuild switch --flake .#navi
```

Use `sudo nixos-rebuild test --flake .#navi` to activate without changing the boot default.

## Health checks and logs

```bash
systemctl --failed
systemctl status tailscaled nixos-upgrade.timer restic-backup-home-directories.timer
journalctl -u nixos-upgrade.service --since -2d
sudo iptables -S nixos-fw
tailscale status
findmnt /mnt/share
```

## Common failure modes

| Symptom | Likely cause | Check |
|---|---|---|
| `/mnt/share` not mounted | NAS unreachable, or `nas-credentials` missing | `systemctl status mnt-share.mount`; `journalctl -u mnt-share.mount` |
| OpenCode cannot reach Inkling | Not routed through pfSense, wrong source in `allowedClients`, or key mismatch | [r730 failure modes](r730.md#common-failure-modes) |
| `NodeDown` alert for navi | Tailscale down or NAT path broken | `tailscale status`; [`monitoring-tailscale-nat.md`](../monitoring-tailscale-nat.md) |
| Upgrade fails overnight | Input fetch or evaluation failure | `journalctl -u nixos-upgrade.service`; see [KG-01](../KNOWN-GAPS.md#kg-01-flakelock-is-missing-the-pulsemeeter-pin) |
| Home restic job fails | Repository path full, or secret missing | `journalctl -u restic-backup-home-directories` |

## Observations and open questions

- The Steam ports are open on every non-trusted interface, including `tailscale0` if it is not trusted. Whether that is intended is not stated.
- `programs.corectrl` and `huggingfaceCli` are only used here; the CLI package has no documented consumer in the repository.
- Merged [#922](https://github.com/aljam/nixlab/pull/922) removed the Qwen provider. `host-baseline` is enabled by `server-core`, which desktops do not import, so it does not run here. See [Pending changes](../PENDING-CHANGES.md).
