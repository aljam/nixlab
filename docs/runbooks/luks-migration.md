# LUKS migration runbook

## Purpose

This runbook migrates an existing unencrypted NixOS desktop system disk to a
LUKS-encrypted root filesystem without attempting an unsupported or high-risk
in-place conversion of the running system.

The preferred approach is:

1. Back up the host and prove the backup can be read.
2. Copy the Restic repository and any unprotected data off the host.
3. Reprovision the system disk using a LUKS-enabled Disko/NixOS layout.
4. Restore user data from a verified backup.
5. Create and verify a new backup from the encrypted host.
6. Retain the original disk until the new installation is validated.

This approach is safer than attempting to encrypt a live root filesystem in place.

## Scope

Applies to desktop hosts managed by this flake:

- `navi`
- `oryx`

This runbook covers the **system disk only**. It does not migrate separate
Btrfs data disks, ZFS pools, external drives, or other storage volumes.

Do **not** apply this runbook to server hosts unless their storage layout,
backup coverage, and service dependencies have been independently reviewed.

## Risk profile

Encrypting an existing root filesystem is a destructive, boot-critical operation.
A failed in-place conversion can leave the host unbootable.

NixOS supports LUKS through `boot.initrd.luks.devices`, but the standard,
supported path is to create the LUKS container and filesystem during
provisioning. This runbook does not attempt to convert the existing root
filesystem in place.

## Preconditions

Before starting:

- Confirm the host has a current, verified Restic backup.
- Confirm the backup can be restored; do not rely on an untested backup.
- Confirm all important local data is included in the backup or explicitly exported.
- Confirm the flake builds and the host configuration is committed.
- Confirm you have a separate bootable NixOS ISO.
- Confirm you have the LUKS passphrase stored in the approved password manager.
- Confirm you have a second recovery passphrase or recovery key.
- Confirm the SOPS recipient/key continuity plan for the host.
- Confirm the target disk is correctly identified before any destructive command.
- Confirm the original disk or a complete disk image will remain available for rollback.

Never rely on `/dev/sdX` names alone. Identify disks by model, serial number,
size, and stable `/dev/disk/by-id/` paths.

## Required information

Record the following before beginning:

```bash
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,MOUNTPOINTS,MODEL,SERIAL
blkid
sudo fdisk -l
cat /etc/fstab
sudo zpool status
sudo zpool list -H -o name,health
sudo btrfs filesystem show
sudo swapon --show
```

Save the output outside the host being migrated.

## Backup gate

Do not proceed until every item below is true:

- [ ] The latest `home-directories` Restic snapshot is fresh.
- [ ] The Restic repository has passed verification.
- [ ] A complete copy of the Restic repository exists outside the host being migrated.
- [ ] The off-host repository copy is readable with the Restic password.
- [ ] Any data outside `/home` that must survive migration has been exported off-host.
- [ ] The LUKS recovery passphrase is stored in the approved password manager.
- [ ] The original disk or a complete disk image remains available for rollback.

A backup that remains only on the disk being encrypted is not an acceptable
recovery source for this migration.

### Confirm desktop backup

For `navi` or `oryx`, run:

```bash
sudo systemctl list-timers 'restic-*'
sudo systemctl status restic-backup-home-directories.service
sudo journalctl -u restic-backup-home-directories.service -n 100 --no-pager
```

List snapshots:

```bash
sudo -i
export RESTIC_REPOSITORY=/var/lib/restic-backup/repo
export RESTIC_PASSWORD_FILE=/run/secrets/restic-backup-password
restic snapshots
```

Confirm that the newest snapshot is recent and successful.

### Verify repository integrity

```bash
sudo systemctl start restic-verify-home-directories.service
sudo systemctl status restic-verify-home-directories.service
sudo journalctl -u restic-verify-home-directories.service -n 100 --no-pager
```

Do not proceed if verification fails.

## Copy the repository off-host

Because the Restic repository is stored locally on the protected host, copy it
to an external encrypted disk, another trusted host, or another approved
off-host location before changing the system disk.

Use a destination that is not on the disk being migrated.

```bash
sudo rsync --archive --hard-links --delete \
  /var/lib/restic-backup/repo/ \
  /mnt/off-host/restic/<host>-repo/
```

Verify that the copy is readable:

```bash
sudo -i
export RESTIC_REPOSITORY=/mnt/off-host/restic/<host>-repo
export RESTIC_PASSWORD_FILE=/run/secrets/restic-backup-password
restic snapshots
restic check
```

Record the destination, snapshot ID, and verification result in the migration
notes.

## Export data outside `/home`

The desktop backup job covers `/home`. Before migration, identify and export
anything else that must survive:

- SSH, GPG, SOPS/age, and YubiKey-related material
- Browser profiles, if needed
- Local application state outside `/home`
- Configuration outside `/etc/nixos`
- Downloads, media, or other local files not already protected elsewhere

Save current disk and mount information:

```bash
sudo cp -a /etc/nixos /var/tmp/luks-migration-etc-nixos
sudo cp -a /etc/fstab /var/tmp/luks-migration-fstab
sudo blkid > /var/tmp/luks-migration-blkid.txt
sudo lsblk -f > /var/tmp/luks-migration-lsblk.txt
```

Copy these artifacts to the off-host backup location.

## Host freeze

Before shutting down:

```bash
sudo systemctl stop restic-backup-home-directories.timer
sudo systemctl stop restic-backup-home-directories.service
```

Notify any users of the desktop and confirm no active work is in progress.

Shut down cleanly:

```bash
sudo systemctl poweroff
```

## Prepare the replacement layout

Use a Disko configuration that creates:

- An unencrypted EFI System Partition mounted at `/boot`
- A LUKS2 encrypted root partition
- A Btrfs filesystem inside the LUKS container
- Encrypted swap, or no swap if the host has sufficient RAM and swap is not required
- Separate encrypted data partitions only when their data must remain local

Do not place sensitive data on an unencrypted `/boot` partition.

The NixOS configuration must include the LUKS device in early boot:

```nix
boot.initrd.luks.devices."cryptroot" = {
  device = "/dev/disk/by-id/<TARGET-DISK-ID>-part2";
};
```

The root filesystem then uses the UUID of the Btrfs filesystem inside the
unlocked LUKS container:

```nix
fileSystems."/" = {
  device = "/dev/disk/by-uuid/<DECRYPTED-BTRFS-UUID>";
  fsType = "btrfs";
};
```

Do not reuse the old unencrypted root UUID in the new configuration.

For `navi`, review its existing separate `/mnt/Games`, `/mnt/Vidya`, and
`/mnt/Vault` mounts before deciding whether they remain on separate disks or
are included in the migration. Do not assume they are part of the system disk.

## Provision the encrypted host

Boot the NixOS installer from the prepared ISO.

Confirm the target disk before proceeding:

```bash
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,MOUNTPOINTS,MODEL,SERIAL
```

Apply the prepared Disko configuration only after verifying the target device.

Do not run broad disk-wipe commands against `/dev/sdX` unless the device has
been positively identified.

After provisioning, boot into the new NixOS installation and confirm:

```bash
lsblk -f
sudo cryptsetup status cryptroot
findmnt /
findmnt /boot
sudo swapon --show
systemctl --failed
```

Expected results:

- `/` is mounted from the decrypted LUKS-backed Btrfs filesystem.
- `/boot` remains unencrypted and mounted.
- The LUKS container is active.
- There are no failed systemd units.

## Restore user data

Restore `/home` from the verified off-host repository copy.

Use the established Restic restore procedure and verify ownership, permissions,
and expected files after restoration.

Do not restore secrets into a world-readable location.

## Validate the migrated host

Run the following checks after the first successful boot:

```bash
systemctl --failed
systemctl status sops-nix.service
systemctl status tailscaled.service
systemctl status restic-backup-home-directories.timer
sudo restic snapshots --repo /var/lib/restic-backup/repo
sudo btrfs filesystem show /
sudo btrfs scrub status /
```

Also verify:

- Desktop login works.
- Home Manager generation applies successfully.
- Hyprland, Waybar, Rofi, Mako, audio, networking, and KDE Connect work.
- Tailscale joins the tailnet and can reach expected hosts.
- SSH access works.
- SOPS secrets decrypt successfully.
- Backups run successfully against the new host.
- Monitoring reports the host as healthy.

## Post-migration backup

Do not erase, repurpose, or discard the original unencrypted disk until the
new encrypted host has produced a fresh backup and the off-host copy contains
that new snapshot.

### Start a fresh backup

```bash
sudo systemctl start restic-backup-home-directories.service
sudo systemctl status restic-backup-home-directories.service
sudo journalctl -u restic-backup-home-directories.service -n 100 --no-pager
```

### Verify the new snapshot

```bash
sudo -i
export RESTIC_REPOSITORY=/var/lib/restic-backup/repo
export RESTIC_PASSWORD_FILE=/run/secrets/restic-backup-password
restic snapshots
restic ls latest | head -n 100
```

Confirm that the newest snapshot was created after the migration and includes
the expected `/home` paths.

### Update the off-host copy

```bash
sudo rsync --archive --hard-links --delete \
  /var/lib/restic-backup/repo/ \
  /mnt/off-host/restic/<host>-repo/
```

Verify the updated off-host copy:

```bash
sudo -i
export RESTIC_REPOSITORY=/mnt/off-host/restic/<host>-repo
export RESTIC_PASSWORD_FILE=/run/secrets/restic-backup-password
restic snapshots
restic check
```

Only after the fresh local backup and updated off-host copy have succeeded
should the original unencrypted disk be erased, repurposed, or discarded.

## Rollback plan

Keep the original disk or a complete disk image available until the encrypted
installation has been validated and a post-migration backup has been verified.

If the new installation fails before the old disk is erased:

1. Power off the host.
2. Reconnect or select the original disk.
3. Boot the original unencrypted installation.
4. Restore any missing data from the verified off-host backup.
5. Investigate the failure before retrying.

If the original disk has already been erased, recovery depends entirely on the
verified off-host backup. Do not proceed with a migration unless that recovery
path is acceptable.

## Post-migration tasks

After validation:

- Remove obsolete unencrypted filesystem entries from the host configuration.
- Update `hosts/<host>/hardware-configuration.nix` or the Disko configuration.
- Commit the final host configuration.
- Run `nix flake check`.
- Re-enable backup timers.
- Confirm monitoring backup freshness and absence of failed units.
- Update host documentation and inventory.
- Store the LUKS recovery passphrase in the approved password manager.

## Explicitly out of scope

This runbook does not cover:

- In-place encryption of a live root filesystem.
- Converting an existing ZFS pool to encrypted ZFS.
- Migration of separate Btrfs data disks or external drives.
- Remote headless server migrations.
- Secure Boot key enrollment.
- YubiKey-based LUKS unlock configuration.

Treat each of those as a separate, carefully reviewed change.
