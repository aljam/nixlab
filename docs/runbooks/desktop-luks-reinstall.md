# Encrypt the desktop disks (reinstall plan)

Plan for [KG-38](../KNOWN-GAPS.md#kg-38-desktop-disks-are-not-encrypted): put LUKS2 under the Btrfs filesystems on `navi` and `oryx`. A Btrfs root cannot be encrypted in place, so each desktop is reinstalled once, from its own configuration, with `/home` restored from Restic.

Status: plan only. Nothing here has been run. The commands follow the [NixOS manual](https://nixos.org/manual/nixos/stable/#sec-luks-file-systems), the [crypttab manual](https://www.freedesktop.org/software/systemd/man/latest/crypttab.html) and the repository's own configuration. Rehearse Phase 2 and Phase 3 in a throwaway VM with a virtual disk before the first real run.

- [Decisions](#decisions)
- [What is erased and what is kept](#what-is-erased-and-what-is-kept)
- [Ordering rule](#ordering-rule)
- [Phase 0: Prepare on the running system](#phase-0-prepare-on-the-running-system)
- [Phase 1: Boot the installer](#phase-1-boot-the-installer)
- [Phase 2: Wipe and encrypt](#phase-2-wipe-and-encrypt)
- [Phase 3: Restore state and install](#phase-3-restore-state-and-install)
- [Phase 4: First boot](#phase-4-first-boot)
- [Verify](#verify)
- [When something goes wrong](#when-something-goes-wrong)
- [After both hosts are done](#after-both-hosts-are-done)

## Decisions

| Decision | Choice | Reason |
|---|---|---|
| Order | `navi` first, then `oryx` | `navi` is stationary and `oryx` stays usable as a fallback. `oryx` is the host that is more likely to be lost, so do not leave it unencrypted for long |
| Layout | Keep the existing partitions. Keep the ESP as it is. Re-create only the root (and on `oryx` the `/home`) filesystems inside LUKS2 | The ESP UUID, the firmware boot entries and the enrolled Secure Boot keys stay valid. Fewer moving parts than repartitioning |
| One container per Btrfs filesystem | `cryptroot` on both hosts, `crypthome` on `oryx` | `oryx` has `/` and `/home` on separate filesystems ([`hardware-configuration.nix`](../../hosts/oryx/hardware-configuration.nix)). Leaving `/home` out would encrypt everything except the data that matters |
| Passphrase | One strong passphrase for both containers on a host | systemd checks the kernel keyring before asking again, so one prompt is expected. If the second prompt appears, type it twice |
| Swap | A third LUKS2 container, `cryptswap`, with the same passphrase. No hibernation | Every identifier in the configuration is then one that is generated up front, so the host change can be written and built before the disk is touched. A random-key swap (`swapDevices.*.randomEncryption`) would need the swap partition's PARTUUID, which only the host knows, and its [option description](https://search.nixos.org/options?channel=unstable&show=swapDevices.*.randomEncryption.enable&query=randomEncryption) warns against hibernating with it. Hibernation stays off: there is no `resumeDevice`. If you want it later, it is a separate change |
| Device paths | Containers by a LUKS UUID chosen in advance (`cryptsetup luksFormat --uuid`) | The UUID is part of the configuration before the disk exists, so the host pull request can be reviewed and built by CI first. The installer finds partitions by PARTUUID, which is only ever typed on the command line |
| Filesystem names | `/dev/mapper/cryptroot` and `/dev/mapper/crypthome` | Same form as the NixOS manual. No Btrfs UUID is needed in the configuration |
| Unlock | Passphrase only | TPM2 or FIDO2 unlock is a later, separate change. Writing a new `dbx` changes PCR 7 ([Secure Boot](secure-boot.md#step-7-verify)), so seal nothing to a PCR yet |
| TRIM through the container | Off (`allowDiscards` unset) | The [crypttab manual](https://www.freedesktop.org/software/systemd/man/latest/crypttab.html) says discard has security implications. The cost on a desktop NVMe drive is small. Revisit if write speed drops |
| Scope | Only the disks that hold the operating system and `/home` are encrypted. `/mnt/Games`, `/mnt/Vidya` and `/mnt/Vault` on `navi` are left alone | Owner decision: the OS disks are the ones that need protecting. Those three keep their current filesystems and mounts |

## What is erased and what is kept

Take the UUIDs from `hardware-configuration.nix` and check them against `lsblk -f` before wiping anything.

| Host | Erased and re-created | Kept as is |
|---|---|---|
| `navi` | Root Btrfs `ed12e4ea-5204-4daf-87b4-944d2f97c5a4` (holds `/` and `/home`). Swap `369c6748-e2b5-4e5b-995f-4871b64a3b5c` is wiped and re-created as an encrypted swap container | ESP `0DFC-F1C6`. `/mnt/Games` `c68af57a-274f-408d-bdd9-58f7c203bb02`, `/mnt/Vidya` `7e38280a-0946-4d28-b888-b08e0601a2d6`, `/mnt/Vault` `f357ff7f-f97a-4b54-98d0-d3178311c7e5` |
| `oryx` | Root Btrfs `ffd0752b-fc1e-4817-bc61-c791bb776693`. `/home` Btrfs `67663c3b-a685-40cf-934f-589ab8c0e422`. Swap `20c099d7-baed-4e2e-bf54-adc9d966cd62` is wiped and re-created as an encrypted swap container | ESP `4218-E857` |

Whether the two `oryx` filesystems are partitions of one drive or two drives is not in the repository. Phase 0 finds out.

## Ordering rule

Hosts upgrade themselves every night from the `release` branch, and CI moves `release` to each `main` commit that passes ([Updates](../UPDATES.md)). That makes the timing of the merge matter more than the build:

- Do not merge the host's configuration change before the reinstall. The old, unencrypted system would pick it up from `release`, switch to a configuration that waits for a LUKS device that does not exist, and fail at its next boot.
- Install from the unmerged branch. Merge as soon as the new system is up, and stop its upgrade timer until `release` contains the merge. The new system is otherwise one night away from switching back to the unencrypted configuration. The timer is persistent, so it also fires after boot if 04:00 passed while the machine was off.
- Do one host at a time and start early in the day.

## Phase 0: Prepare on the running system

Nothing in this phase changes the disks.

### 0.1 Inventory

```bash
lsblk -o NAME,SIZE,TYPE,FSTYPE,UUID,PARTUUID,MOUNTPOINTS
findmnt -no SOURCE,TARGET,FSTYPE /  /boot  /home
sudo du -sh /home /var/lib/restic-backup/repo
```

Write down the partition behind each UUID in the table above, as a `/dev/disk/by-partuuid/...` path. Never use `/dev/nvme0n1p3`-style names for wiping: they can change between boots. If a UUID is not found, stop and fix the table first.

### 0.2 Choose the UUIDs and write the configuration

One new UUID per LUKS container:

```bash
uuidgen   # one per container: navi needs two (root, swap), oryx three (root, home, swap)
```

The draft pull requests for the hosts ([navi #982](https://github.com/aljam/nixlab/pull/982), [oryx #983](https://github.com/aljam/nixlab/pull/983)) already carry a set of UUIDs and the matching `luksFormat` commands. One host per pull request (`AGENTS.md`). Each changes `hosts/<host>/hardware-configuration.nix` like this:

```nix
boot.initrd.luks.devices = {
  cryptroot.device = "/dev/disk/by-uuid/<UUID chosen for root>";
  cryptswap.device = "/dev/disk/by-uuid/<UUID chosen for swap>";
};

fileSystems."/" = {
  device = "/dev/mapper/cryptroot";
  fsType = "btrfs";
};

swapDevices = [ { device = "/dev/mapper/cryptswap"; } ];
```

On `oryx` add a third container for home and point `/home` at it:

```nix
boot.initrd.luks.devices.crypthome.device = "/dev/disk/by-uuid/<UUID chosen for home>";

fileSystems."/home" = {
  device = "/dev/mapper/crypthome";
  fsType = "btrfs";
};
```

Leave the `/boot` entry and the unrelated lines alone. The initrd is systemd based ([scripted stage 1 is removed in the pinned nixpkgs](https://github.com/NixOS/nixpkgs/blob/c555305170f8bdcc9d420912c04cdf3d6d61d08c/nixos/modules/system/boot/luksroot.nix)). The NixOS default initrd modules already include USB and PS/2 keyboard drivers for the passphrase prompt ([`kernel.nix`](https://github.com/NixOS/nixpkgs/blob/c555305170f8bdcc9d420912c04cdf3d6d61d08c/nixos/modules/system/boot/kernel.nix)), so no extra module is expected. Verify that on the first boot, with the installer USB at hand.

Do not merge these pull requests yet ([Ordering rule](#ordering-rule)). CI evaluates them, which catches a typo in the configuration before the disk is touched.

### 0.3 Check the installer will not compile the kernel

The installer starts with an empty store and only `cache.nixos.org`. The desktops use the CachyOS kernel, whose cache may not be configured ([KG-37](../KNOWN-GAPS.md#kg-37-desktop-kernel-cache-is-not-configured)). If the install starts compiling a kernel it can take hours and exhaust the installer's memory. Rehearsal in a VM shows this early. The caches in use are listed in `modules/features/nix-cache.nix`; Phase 3 passes them to the installer.

### 0.4 Back up the state that is not in the flake

The operating system comes from the flake. These do not:

| What | Why it must survive |
|---|---|
| `/etc/ssh/ssh_host_*` | The SOPS identity of the host is derived from the Ed25519 host key ([Secrets](../SECRETS.md#replace-or-rebuild-a-host)). Without it the host cannot decrypt anything, and `aljam` cannot log in |
| `/var/lib/sbctl` | The Secure Boot signing keys. With them the firmware's enrolled keys stay valid and nothing is re-enrolled ([Secure Boot](secure-boot.md#step-1-create-the-keys)) |
| `/var/lib/tailscale` | The Tailscale node identity. A new node gets a new address, but the fleet addresses in the configuration (`fleet.<host>.ip`) are fixed |
| `/home` (through Restic) | The user data. `/mnt/Games`, `/mnt/Vidya` and `/mnt/Vault` on `navi` are separate filesystems and stay where they are |
| Optional: `/etc/NetworkManager/system-connections`, `/var/lib/bluetooth` | Saved networks and Bluetooth pairings. Recreate them by hand if you skip this |

Use an external drive that is not the disk being wiped. It will hold the host's private keys, so encrypt the state archive:

```bash
sudo tar -C / -cp etc/ssh/ssh_host_ed25519_key etc/ssh/ssh_host_ed25519_key.pub \
  etc/ssh/ssh_host_rsa_key etc/ssh/ssh_host_rsa_key.pub \
  var/lib/sbctl var/lib/tailscale \
  | age -p > /run/media/<user>/<drive>/<host>-state.tar.age
```

`age -p` asks for a passphrase. Use a passphrase rather than a key file because the installer has no copy of your age identity, and a key file next to the archive would protect nothing. Store the passphrase in the password manager, separate from the LUKS one.

For `/home`, take a fresh snapshot, then copy the repository. The data in a Restic repository is already encrypted ([Backups](../BACKUPS.md#restoring-data)):

```bash
sudo systemctl start restic-backup-home-directories.service
journalctl -u restic-backup-home-directories.service -n 20 --no-pager
sudo rsync -a /var/lib/restic-backup/repo/ /run/media/<user>/<drive>/<host>-restic-repo/
```

The repository password is the SOPS secret `restic-backup-password`. Put it in your password manager now, from a trusted machine, without pasting it into chat, issues or logs. The installer cannot decrypt it.

### 0.5 Gate: prove the backup before wiping

All of these must be true. After the wipe there is no way back.

- [ ] `restic -r <copy> snapshots` lists a snapshot from today, using the password from the password manager.
- [ ] `restic -r <copy> check --read-data-subset=5%` reports no errors.
- [ ] A test restore of a few real files to a scratch directory matches the originals (`restic restore latest --target /var/tmp/restore-check --include <path>`).
- [ ] The state archive decrypts and `tar -tzf` lists `etc/ssh`, `var/lib/sbctl` and `var/lib/tailscale`.
- [ ] The LUKS passphrase is chosen and stored in the password manager, and the UUID table was checked against `lsblk -f`.
- [ ] The installer USB boots on this machine (do this now, not later). With Secure Boot enforcing, the firmware refuses the stock NixOS ISO because it is not signed with your keys. Turn enforcement off in the firmware setup for the installer (menus: [Secure Boot, Step 5](secure-boot.md#step-5-enter-setup-mode-in-the-firmware)), without using any option that clears or resets the keys. Check that you know the firmware administrator password, if you set one.
- [ ] `oryx`: on AC power. `navi`: the other host is available for searching and fixing.

## Phase 1: Boot the installer

Boot the stock NixOS minimal ISO, or the repository's installer image once it is merged. Secure Boot enforcement stays off for the installer and for the first boot of the new system ([Phase 4](#phase-4-first-boot)). Connect the network and attach the external drive.

```bash
sudo -i
lsblk -f   # check again: the UUIDs must match the table
```

## Phase 2: Wipe and encrypt

Set the variables from the Phase 0 inventory, then check each one. A wrong path here destroys the wrong partition.

```bash
ROOT_PART=/dev/disk/by-partuuid/<root partition>
SWAP_PART=/dev/disk/by-partuuid/<swap partition>
ESP=/dev/disk/by-uuid/<ESP UUID from the table>
LUKS_ROOT_UUID=<root UUID from the host pull request>
LUKS_SWAP_UUID=<swap UUID from the host pull request>

lsblk -f "$ROOT_PART" "$SWAP_PART" "$ESP"   # compare with the table
```

Old plaintext stays on the drive after `luksFormat`: LUKS only writes its header and what you write afterwards. Discard the old contents first. If `blkdiscard` reports that discard is not supported, zero-fill through the mapper after opening instead (`dd if=/dev/zero of=/dev/mapper/cryptroot bs=1M status=progress`; it ends with "No space left", which is expected).

```bash
blkdiscard -f "$ROOT_PART"
blkdiscard -f "$SWAP_PART"      # the old swap holds memory pages from the old system

cryptsetup luksFormat --type luks2 --uuid "$LUKS_ROOT_UUID" "$ROOT_PART"
cryptsetup open "$ROOT_PART" cryptroot
mkfs.btrfs /dev/mapper/cryptroot

cryptsetup luksFormat --type luks2 --uuid "$LUKS_SWAP_UUID" "$SWAP_PART"
cryptsetup open "$SWAP_PART" cryptswap
mkswap /dev/mapper/cryptswap
```

Use the same passphrase for every container on the host.

Discarding an SSD gives no guarantee that every old block is unreadable. If the old disk contents are still a concern, a whole-disk secure erase (`nvme format --ses=1`) is the stronger step. It also removes the ESP and the other partitions, so partitions, the ESP UUID in the configuration and the firmware boot entries would need re-creating. This plan does not do that.

`oryx` only, the same for `/home`:

```bash
HOME_PART=/dev/disk/by-partuuid/<home partition>
LUKS_HOME_UUID=<home UUID from the host pull request>
blkdiscard -f "$HOME_PART"
cryptsetup luksFormat --type luks2 --uuid "$LUKS_HOME_UUID" "$HOME_PART"
cryptsetup open "$HOME_PART" crypthome
mkfs.btrfs /dev/mapper/crypthome
```

Back up each LUKS header (repeat for `$SWAP_PART`, and `$HOME_PART` on `oryx`). A damaged header makes the data unrecoverable, and a backup of it is a few megabytes:

```bash
cryptsetup luksHeaderBackup "$ROOT_PART" --header-backup-file /run/media/<user>/<drive>/<host>-cryptroot.header
```

Mount everything where the installer expects it:

```bash
mount /dev/mapper/cryptroot /mnt
mkdir -p /mnt/boot /mnt/home
mount -o fmask=0077,dmask=0077 "$ESP" /mnt/boot
mount /dev/mapper/crypthome /mnt/home      # oryx only
```

## Phase 3: Restore state and install

Restore the state before installing, because Lanzaboote signs the boot files during the install and needs the old keys:

```bash
nix shell nixpkgs#age nixpkgs#restic
age -d /run/media/<user>/<drive>/<host>-state.tar.age | tar -C /mnt -xp
ls -l /mnt/var/lib/sbctl /mnt/etc/ssh
```

Restore `/home`. Restic prompts for the repository password:

```bash
restic -r /run/media/<user>/<drive>/<host>-restic-repo restore latest --target /mnt --include /home
```

Restic records numeric owners. The declared user `aljam` must have the same UID as before; check `id aljam` on the first boot and fix with `chown -R` if it differs.

Install from the unmerged branch. Pass the same caches as `modules/features/nix-cache.nix` so the installer fetches what CI already built:

```bash
nixos-install --no-root-passwd \
  --flake "github:aljam/nixlab?ref=<branch of the host's pull request>#<host>" \
  --option extra-substituters "<URLs from nix-cache.nix, space separated>" \
  --option extra-trusted-public-keys "<keys from nix-cache.nix, space separated>"
```

Then:

```bash
ls /mnt/boot/EFI/Linux      # one image per generation; remove leftovers from the old system by hand
umount -R /mnt
cryptsetup close cryptroot  # and cryptswap, plus crypthome on oryx
```

## Phase 4: First boot

1. Boot the new system, still with Secure Boot enforcement off. The passphrase prompt appears before the login screen. If the keyboard does not work, use an external USB keyboard and see [When something goes wrong](#when-something-goes-wrong).
2. Stop the upgrade timer: `sudo systemctl stop nixos-upgrade.timer`. It stays stopped until the next reboot.
3. Merge the host's pull request. Wait for CI to move `release` to the merge commit: `git ls-remote https://github.com/aljam/nixlab refs/heads/release`.
4. When `release` has it, `sudo systemctl start nixos-upgrade.timer`. Check that main produces no change: `sudo nixos-rebuild dry-activate --flake github:aljam/nixlab#<host>`.
5. Turn Secure Boot enforcement back on in the firmware setup, reboot and enter the passphrase. The keys enrolled earlier are still valid because `/var/lib/sbctl` came back unchanged. If the machine does not boot, turn enforcement off again and see the table below.

## Verify

```bash
lsblk -f                                   # crypto_LUKS on the root and swap partitions (and home on oryx)
sudo cryptsetup status cryptroot           # type LUKS2, cipher aes-xts-plain64
swapon --show                             # /dev/mapper/cryptswap. Hibernation is not configured
sudo bootctl status | grep -i 'secure boot'   # enabled (user)
sudo sbctl status
systemctl --failed
tailscale status                           # same node, no new login
sudo systemctl start restic-backup-home-directories.service
```

Also confirm that the SOPS secrets arrived without printing them: `sudo ls /run/secrets` (names only). Reboot once more and confirm the prompt, then reboot with the external drive unplugged.

## When something goes wrong

| Symptom | Cause | What to do |
|---|---|---|
| Waits for `/dev/disk/by-uuid/...` in the initrd | The UUID in the configuration is not the LUKS UUID | Boot the installer, `cryptsetup luksUUID "$ROOT_PART"`, fix the configuration, `nixos-enter`, `nixos-rebuild boot` |
| Prompt appears but the keyboard does nothing | Keyboard module missing in the initrd, or a USB keyboard on a hub | Use an external USB keyboard. If it persists, boot the installer, open the container, `nixos-enter` and add the keyboard module to `boot.initrd.availableKernelModules` |
| Firmware refuses the installer | Secure Boot is enforcing and the ISO is unsigned | Turn enforcement off for the installer, as in the Phase 0 gate |
| Firmware refuses the installed system | The Secure Boot keys were not restored before the install | `sudo sbctl verify`. Restore `/var/lib/sbctl` and reinstall the bootloader, or turn Secure Boot off in the firmware and follow the [Secure Boot runbook](secure-boot.md) again |
| `aljam` cannot log in, secrets are missing | The SSH host key was not restored | Restore `/etc/ssh/ssh_host_*` from the state archive and reboot. If the key is gone, follow [Replace or rebuild a host](../SECRETS.md#replace-or-rebuild-a-host) |
| Tailscale asks to log in | `/var/lib/tailscale` was not restored | Restore it, or log in again and update the fleet address in the configuration |
| The install compiles a kernel | The cache is missing ([KG-37](../KNOWN-GAPS.md#kg-37-desktop-kernel-cache-is-not-configured)) | Stop, add the cache to the command, or rehearse and fix the cache first |
| Restored files have the wrong owner | The UID of `aljam` differs | `chown -R aljam:users /home/aljam` after checking the declared UID |

Rolling back after Phase 2 means repeating the install with an unencrypted layout from the same restic copy. Before Phase 2 nothing has changed.

## After both hosts are done

- Mark KG-38 closed and drop the "no disk encryption" sentence in [Secure Boot](secure-boot.md). Update the `Disks` row in `docs/hosts/navi.md` and `docs/hosts/oryx.md`.
- Enrol a recovery key on each container so a forgotten passphrase is not fatal: `sudo systemd-cryptenroll --recovery-key <partition>`. Print it and keep it offline.
- Consider, in separate changes, TPM2 unlock, `allowDiscards`, and making the installer image import `modules/features/nix-cache.nix` so Phase 3 needs no extra options.
- Restic still writes its repository to the same disk ([KG-04](../KNOWN-GAPS.md#kg-04-all-restic-repositories-are-local-to-the-host-they-protect)). Encryption protects a stolen disk, not a dead one.
