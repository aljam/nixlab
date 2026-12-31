# Syncthing

Syncthing keeps selected folders in sync across `navi`, `oryx`, `r730xd`, and
the Steam Deck. `r730xd` is the always-on hub. The module is
`modules/features/syncthing.nix`. Desktops enable it from
`modules/roles/desktop-node.nix`; `r730xd` enables it in
`hosts/r730xd/configuration.nix`.

This page is the operator guide. Firewall sources and ports are also listed
in [Networking](NETWORKING.md).

## What the module sets

| Setting | Value |
|---|---|
| GUI | `127.0.0.1:8384` only. Port 8384 is not opened in the firewall |
| Sync ports | TCP and UDP 22000, plus local discovery UDP 21027 |
| Allowed sources | `networking.sshAllowedSources`: home LAN `192.168.1.0/24` and Tailscale `100.64.0.0/10` |
| Discovery | Local LAN announcements on. Global discovery, relays, and NAT-PMP/UPnP off |
| Devices and folders | `overrideDevices = false` and `overrideFolders = false`, so GUI pairing is not wiped on rebuild |
| Desktop identity | User `aljam`, group `users`, data in `/home/aljam`, config in `/home/aljam/.config/syncthing` |
| Hub identity | System user `syncthing`, data in `/mnt/media/syncthing` |
| Obsidian vault | Desktops: `/home/aljam/Documents/Obsidian`. Hub: `/mnt/media/syncthing/Obsidian`. Created by tmpfiles; share it in the GUI |

Desktops apply the source restriction with iptables `extraCommands`. `r730xd`
uses nftables `extraInputRules`. `openDefaultPorts` stays false.

The unit uses the shared systemd sandbox. `dataDir`, `configDir`, the
database directory, the Obsidian vault, and any folder path declared in Nix
stay writable. A folder added only in the GUI, outside those paths, cannot
be written until it is declared. On the desktops those paths are under
`/home/aljam`, so `ProtectHome` stays off for this unit. `ProtectHome=yes`
hides `/home`, and `ReadWritePaths` cannot bring that directory back.

## How sync works on this network

Syncthing talks directly between devices. With global discovery and relays
off, a device finds peers in two ways:

1. **LAN.** Local discovery (UDP 21027) still runs. If both devices are on a
   network whose source addresses are in `networking.sshAllowedSources`, they
   can see each other and connect on port 22000.
2. **Tailscale.** Tailscale is a routed overlay, so LAN broadcasts do not
   cross it. Add each peer with a static address such as
   `tcp://<tailscale-or-lan-address>:22000`. Use `networking.fleet.<host>.ip`
   for the desktops and `networking.fleet.r730xd.ip` for the hub. Do not copy
   those addresses into this document.

`r730xd` does not run a Tailscale client. Desktop traffic to the hub uses the
same pfSense Tailscale subnet routing described in
[`monitoring-tailscale-nat.md`](monitoring-tailscale-nat.md). If a connection
fails, check that the source address that arrives at the hub is still in
`192.168.1.0/24` or `100.64.0.0/10`.

Desktop `lanIp` values are on the NAS subnet (`networking.subnets.nas`), which
the monitoring notes describe as isolated from `192.168.1.0/24`. Direct
desktop-to-desktop sync on that subnet is an open question. Tailscale is the
intended path between `navi` and `oryx`.

Because relays are off, two devices sync only when they can open a direct
connection. NAT-PMP is off because this lab does not publish Syncthing on the
WAN.

## Get each device ID

On a NixOS host, after the service has started once:

```bash
# navi or oryx
syncthing device-id --config /home/aljam/.config/syncthing --data /home/aljam/.config/syncthing

# r730xd
sudo -u syncthing syncthing device-id --config /mnt/media/syncthing/.config/syncthing --data /mnt/media/syncthing/.config/syncthing
```

The GUI also shows the ID under **Actions → Show ID**. Record the four IDs
(`navi`, `oryx`, `r730xd`, Steam Deck) before turning on declarative
overrides.

## Access the GUI

On `navi` or `oryx`, open `http://127.0.0.1:8384` in a browser on that
machine.

On `r730xd` the GUI is also loopback-only. Fleet SSH sets
`AllowTcpForwarding = false`, so `ssh -L 8384:127.0.0.1:8384` is rejected.
Read the hub ID with `syncthing device-id` as above, then add devices from
the desktop GUIs. Putting the hub GUI behind Kanidm forward-auth would match
other `r730xd` web apps, but that needs a hostname and HAProxy change outside
this repository.

Do not bind the GUI to `0.0.0.0` and do not add 8384 to
`networking.proxyBackendPorts`.

## Pair the devices

Do this in each GUI, or with `syncthing cli` on the hub.

1. On `navi`, add remote devices `oryx`, `r730xd`, and the Steam Deck. Paste
   each device ID. Set Addresses to `tcp://<peer-address>:22000` (Tailscale
   address for a desktop, `networking.fleet.r730xd.ip` for the hub).
2. Repeat on `oryx` and on the Steam Deck so every pair that should sync
   knows the other side. Syncthing requires both devices to add each other.
3. On `r730xd`, add the three clients. From an SSH session:

```bash
sudo -u syncthing syncthing cli --config /mnt/media/syncthing/.config/syncthing --data /mnt/media/syncthing/.config/syncthing config devices add --device-id <DEVICE-ID> --name navi
```

Use `syncthing cli --help` for the exact flags on the installed version.
Accept the matching prompts on the desktops.

Leave `modules.features.syncthing.overrideDevices` and `overrideFolders` at
`false` until those IDs are recorded. After that, devices and folders can be
declared under `services.syncthing.settings` and the override flags turned
on.

## Steam Deck

The Deck is not a NixOS host. In Desktop Mode, either:

- Install **Syncthing GTK** from Discover / Flatpak, or
- Run Syncthing as a systemd user service with the upstream binary.

Match this lab: GUI on `127.0.0.1:8384`, global discovery off, relays off,
NAT traversal off, local discovery on. If the Deck should sync away from
home, join the same Tailscale network as the desktops and use Tailscale
addresses. Allow TCP/UDP 22000 and UDP 21027 only from the LAN and Tailscale
sources if the Deck firewall is enabled.

## Folders to share

Create the folders in the GUI. Suggested shares:

| Folder | Typical path | Share with |
|---|---|---|
| Emulator saves and states | RetroArch saves/states under the user config or `~/.local/share` | `navi`, `oryx`, Steam Deck, hub |
| Recomp / PC-port saves | The save directory used by Gen1Recomp, Gen2Recomped, or the Pokémon XD port | same |
| Obsidian vault | `/home/aljam/Documents/Obsidian` on desktops; `/mnt/media/syncthing/Obsidian` on the hub | `navi`, `oryx`, hub |

On the hub, keep folder paths under `/mnt/media/syncthing`. Prefer
**Send & Receive** for working copies. The hub can stay **Send & Receive** as
well so a desktop that is offline still catches up later.

Do not share home-directory roots, SSH keys, or browser profiles.

## Obsidian vault

Obsidian is already installed for `aljam` on `navi` and `oryx`. After
Syncthing has started once, each host has the vault directory and a local
`.stignore` that skips `.obsidian/workspace*.json` and `.trash`. Those
ignore files are not copied between devices.

Share the vault with the hub as well as the other desktop. The hub stays
online when `oryx` is on campus or `navi` is powered off, so the other
machine can catch up later.

1. Pair `navi`, `oryx`, and `r730xd` as in [Pair the devices](#pair-the-devices).
   Use Tailscale addresses for the desktops (`networking.fleet.navi.ip` and
   `networking.fleet.oryx.ip`) and `networking.fleet.r730xd.ip` for the hub.
   Desktop `lanIp` values are on the NAS subnet, which the firewall does not
   admit for Syncthing.
2. On `navi`, open `http://127.0.0.1:8384`, add folder **Obsidian**, path
   `/home/aljam/Documents/Obsidian`, and share it with `oryx` and `r730xd`.
3. On `oryx`, accept the folder (or add it) at the same desktop path and
   share it with `navi` and `r730xd`.
4. On `r730xd`, add or accept folder **Obsidian** at
   `/mnt/media/syncthing/Obsidian`. The hub GUI is loopback-only and SSH
   TCP forwarding is off, so use `syncthing cli` as in the pairing section,
   or accept the share from a desktop after the hub has added that desktop.
5. In Obsidian on each desktop, **Open folder as vault** and choose
   `/home/aljam/Documents/Obsidian`.

Leave `overrideFolders` false so these GUI folders survive a rebuild.

## Backups

Desktop Syncthing data lives under `/home/aljam`, which the
`home-directories` Restic job already covers. `r730xd` backs up
`/mnt/media/syncthing` with the `syncthing` Restic job. See
[Backups](BACKUPS.md).

## After a rebuild

```bash
systemctl status syncthing.service
ss -lntu | grep -E '8384|22000|21027'
```

The GUI socket should be `127.0.0.1:8384`. Port 22000 should listen on the
sync addresses Syncthing chose. If a peer stays disconnected, confirm the
static address, that both sides added each other, and that the firewall
source matches `networking.sshAllowedSources`.
