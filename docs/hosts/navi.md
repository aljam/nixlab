# navi

AMD desktop for daily work, development and gaming. What it shares with `oryx` is in [Hosts](../HOSTS.md#shared-stack-on-every-desktop); the network, secrets and troubleshooting sections here apply to both.

## At a glance

| Item | Value |
|---|---|
| Configuration | `hosts/navi/configuration.nix`, `modules/hardware/navi-desktop.nix` |
| Hardware | AMD CPU and GPU, 3440x1440 display, TV on HDMI |
| Disks | Btrfs, not managed by disko, not encrypted ([KG-38](../KNOWN-GAPS.md#kg-38-desktop-disks-are-not-encrypted)) |
| Rebuild | `just switch`, on the machine |

Only on `navi`:

- CoreCtrl and `amdgpu_top` for the GPU, and the Hugging Face CLI.
- `power-profiles-daemon` for power profiles.
- The TV's HDMI output stays registered when the TV is off, so windows do not move.
- USB autosuspend is off and one USB storage bridge has UAS disabled.

## Network exposure

No port is open to everyone. The iptables rules accept these sources only:

| Port | Service | Allowed from |
|---|---|---|
| 22/tcp | SSH | `networking.sshAllowedSources` |
| Steam ports | Remote Play, local transfers, dedicated server | `networking.sshAllowedSources` |
| 47984, 47989, 47990, 48010/tcp; 47998-48000, 48002, 48010/udp | Sunshine streaming | `networking.sshAllowedSources` |
| 22000/tcp and udp, 21027/udp | Syncthing | `networking.sshAllowedSources` |
| 1714-1764/tcp and udp | KDE Connect | The same, plus the NAS subnet |
| 9100/tcp | Node exporter | Tailscale, through the rule `tailscaled` adds itself |

`sshAllowedSources` is the home LAN and Tailscale.

To set up Sunshine, open `https://localhost:47990`, create a login, then add the host in Moonlight and enter its PIN.

Tailscale accepts routes from other nodes. Whether this machine advertises any is set in the Tailscale admin console, not here. The path the monitoring server uses is in [Tailscale NAT](../monitoring-tailscale-nat.md).

## Services and data

| Area | Detail |
|---|---|
| Backup | Restic job `home-directories`, daily at 03:30, stored on the same machine. It does not protect against losing the disk ([KG-04](../KNOWN-GAPS.md#kg-04-all-restic-repositories-are-local-to-the-host-they-protect)) |
| NAS | `/mnt/share` over CIFS |
| OpenCode | Uses NemoChonk on [r730](r730.md) by default. Perplexity and Qwen4 are also set up, but Qwen4 is switched off on `r730` |
| Syncthing | GUI at `http://127.0.0.1:8384` ([Syncthing](../syncthing.md)) |
| Deploy key | Loaded into `keychain` by interactive fish shells |

## Secrets

| Secret | File | Owner |
|---|---|---|
| `aljam_password`, `llama_api_key`, `perplexity_api_key`, `github_mcp_token`, `urbit_code` | `common.yaml` | `aljam` |
| `nas-credentials` | `nas.yaml` | `root` |
| `restic-backup-password` | `backups.yaml` | `restic-backup` |

Every program `aljam` runs can read the keys `aljam` owns, including AI agents, so keep the tokens narrowly scoped. Every host can decrypt `common.yaml` ([KG-09](../KNOWN-GAPS.md#kg-09-sops-recipients-broader-than-declared-consumers)).

## Common failure modes

| Symptom | Likely cause | Check |
|---|---|---|
| `/mnt/share` is missing | NAS unreachable or wrong credentials | `journalctl -u mnt-share.mount` |
| OpenCode cannot reach the local model | Service stopped, source not allowed, or wrong key | [r730](r730.md#common-failure-modes) |
| `NodeDown` alert | Machine asleep, or Tailscale down | `tailscale status` |
| Nightly upgrade failed | Fetch, evaluation or build error | `journalctl -u nixos-upgrade.service` |
| Home backup failed | Disk full or missing secret | `journalctl -u restic-backup-home-directories` |
| Black screen or no boot after an update | Bad generation | Pick an older one in the boot menu |
