# Recovery

## Before touching disks

Determine whether the host still has usable storage before formatting,
repartitioning, or running Disko.

| Situation | First action |
|---|---|
| Host will not boot, but disks are intact | Boot recovery media and inspect the existing filesystems. Do not format disks or run Disko. |
| A disk has failed, but the ZFS pool is still importable | Replace the failed disk and repair the pool. Do not destroy the pool. |
| The ZFS pool is unavailable or was destroyed | Confirm a usable backup exists before recreating storage. If the only backup repository was on that pool, rebuilding from Git restores configuration, not application data. |
| Rebuilding a desktop or `r820` with replaced disks | Follow the host's hardware configuration and restore from a verified backup. |

On a host with a Restic job, verify that its repository opens and contains a
usable snapshot before erasing disks:

```console
sudo -i
export RESTIC_REPOSITORY=/var/lib/restic-backup/repo
export RESTIC_PASSWORD_FILE=/run/secrets/restic-backup-password
restic snapshots
```

`r730` has no Restic job or local Restic repository. Do not assume its data is
recoverable from Restic; confirm an external copy exists before destroying or
recreating its ZFS pool.

If the repository is unavailable, do not assume that the data can be recovered.
Follow [Backups](BACKUPS.md#before-replacing-hardware) and confirm an external
copy exists before continuing.

For an intact ZFS pool, attempt a normal import first:

```console
zpool import
zpool import -R /mnt <pool>
zfs mount -a
```

Use `zpool import -f` only after confirming that no other system is currently
importing the pool. It can import a pool that is active elsewhere and create
conflicting state.

## SOPS recovery

Before deploying a rebuilt or replaced host:

1. Generate a new age recipient for the host.
2. Update `.sops.yaml` with the new recipient.
3. Remove the retired host recipient.
4. Re-encrypt every secret authorized for that host ([Replace or rebuild a host](SECRETS.md#replace-or-rebuild-a-host), [Add a host recipient](SECRETS.md#add-a-host-recipient)).
5. Run the SOPS recovery drill. Both commands are keyless and never decrypt:

```console
nix build -L .#checks.x86_64-linux.sops-recovery
bash scripts/sops-recovery-drill.sh --all
```

   The earlier command `nix run .#vm -- --run sops-recovery` does not exist: the flake has no `vm` app. The check validates `.sops.yaml` and the files under `secrets/` as inputs and checks metadata only. To prove that a recipient can actually decrypt, run `bash scripts/sops-recovery-drill.sh --host <host> --decrypt` from a machine that holds an operator key. See [Recovery drill](SECRETS.md#recovery-drill).

6. Confirm the host can decrypt only its authorized secrets.
7. Deploy the host only after the drill passes.

For application data, see [Backups](BACKUPS.md#restoring-data). All Restic repositories are on the host they protect ([KG-04](KNOWN-GAPS.md#kg-04-all-restic-repositories-are-local-to-the-host-they-protect)).

## Recover operator access

Keep a console or iDRAC session open until the host is fully recovered. Do not
rely on SSH as the only access path.

If the existing SSH host key is trusted and can be restored, place it at
`/mnt/etc/ssh/ssh_host_ed25519_key` before the first boot:

```console
install -o root -g root -m 0600 /path/to/ssh_host_ed25519_key \
  /mnt/etc/ssh/ssh_host_ed25519_key
```

This preserves the host's SOPS age recipient. If the key is lost or may have
been compromised, do not restore it. Follow [SOPS recovery](#sops-recovery),
generate a new recipient, re-encrypt the host's authorized secrets, and remove
the retired recipient.

The keyless SOPS drill validates metadata only:

```console
nix build -L .#checks.x86_64-linux.sops-recovery
bash scripts/sops-recovery-drill.sh --all
```

To prove that the rebuilt host can decrypt its authorized secrets, run the
decrypting drill from a machine holding an operator key:

```console
bash scripts/sops-recovery-drill.sh --host <host> --decrypt
```

Before closing the recovery session, create or verify a working administrative
login and retain console access. Do not treat successful SSH access as proof
that SOPS recovery succeeded.

## Recovery media

The flake builds its own installer image: `packages.x86_64-linux.installer-iso`, the NixOS minimal image with flakes enabled. It holds no secrets and is not a host ([Flake outputs](FLAKE.md#outputs)).

The first-install procedure is still an open question ([KG-27](KNOWN-GAPS.md#kg-27-deploy-tooling-gaps)). The steps below are the standard NixOS flow applied to this flake. They have not been run end to end on these hosts, so read each command before running it.

### Write the image

```console
nix build .#installer-iso
lsblk
sudo dd if="$(echo result/iso/*.iso)" of=/dev/<usb-device> bs=4M conv=fsync status=progress
```

Confirm `<usb-device>` with `lsblk` first. `dd` overwrites the target without asking.

### Boot and fetch the flake

Boot the stick from the firmware boot menu. On the servers, use the iDRAC virtual console. The image logs in on the console automatically. sshd runs, but accounts have empty passwords, which sshd refuses. Run `passwd` on the console if you need remote login for the session.

```console
ip addr
git clone https://github.com/aljam/nixlab.git
cd nixlab
```

### Mount the disks

| Situation | Do |
|---|---|
| Disks and data are intact, the system will not boot | Do not format anything. Mount the existing filesystems under `/mnt`. For ZFS, run `zpool import -R /mnt <pool>` then `zfs mount -a`. Mount the EFI partition at `/mnt/boot` (the servers also use `/boot2`) |
| Desktop or `r820`, disks replaced | Partition and mount to match `hosts/<host>/hardware-configuration.nix`. New disks have new UUIDs: run `nixos-generate-config --root /mnt`, then change the `fileSystems` and `swapDevices` entries in the repository in a separate PR |
| `r730` or `r730xd`, disks replaced | Recreate the pool layout from `hosts/<host>/disko-config.nix` with `nix run github:nix-community/disko -- --mode destroy,format,mount --flake .#<host>`, then restore data from backup ([Backups](BACKUPS.md#restoring-data)) |

Disko's `destroy` and `format` modes erase every disk named in `disko-config.nix`. On `r730xd` that is the 24-disk `mediapool`, which holds `/` and `/mnt/media`. On `r730` it is the `r730pool` disks. Never run disko against a host that still has a pool you want to keep.

### Install and verify

Restore the host's SSH host key to `/mnt/etc/ssh/ssh_host_ed25519_key` (mode `0600`, owned by root) before the first boot, because `sops-nix` derives the host's age identity from it. If the key is gone, follow [SOPS recovery](#sops-recovery) first. Without a working recipient the host cannot decrypt `aljam_password` and has no usable `aljam` login ([Host onboarding](HOST-ONBOARDING.md#first-installation-not-documented)).

```console
sudo nixos-install --flake .#<host> --no-root-passwd
```

On a Secure Boot desktop, install with Secure Boot off in the firmware and follow [Secure Boot](runbooks/secure-boot.md) afterwards. Then run [Post-recovery verification](#post-recovery-verification).

## Restore PostgreSQL and reconnect clients

Follow [`runbooks/postgresql-restore-drill.md`](runbooks/postgresql-restore-drill.md) to restore the database into a clean, isolated PostgreSQL environment. Do not run `pg_restore` against the production PostgreSQL instance.

After validating the selected dump in the isolated environment:

1. Confirm the expected databases, schemas, tables, and roles are present.
2. Perform the production cutover using the approved recovery procedure.
3. Confirm the TLS certificate is the trusted deployed certificate, not the bootstrap self-signed certificate.
4. Reload PostgreSQL:

```console
sudo systemctl reload postgresql
```

5. From `r730xd`, verify an authenticated TLS connection:

```console
psql "host=<r820-address> dbname=<database> user=<role> sslmode=verify-full"
```

6. Confirm that Matrix and PeerTube can authenticate and read the expected data.
7. After the next successful Prometheus scrape, confirm that the PostgreSQL TLS certificate-expiry alert is resolved.

Do not declare PostgreSQL recovered until an authorized client has completed a successful authenticated query. A listening port or healthy systemd unit alone is not sufficient.

## Post-recovery verification

Check Prometheus and Alertmanager for active or pending alerts. Important
signals include node-exporter targets, filesystem capacity, failed units,
memory pressure, PostgreSQL TCP reachability, and PostgreSQL TLS certificate
expiry.

## Recovery acceptance and rollback

Recovery is complete only when the host provides its required service and a
fresh, verified backup exists.

Check each item before closing the incident:

- Required filesystems are mounted and writable.
- The host decrypts only its authorized SOPS secrets.
- SSH access works from an authorized management host.
- Critical services are reachable and functional from an authorized client.
- Prometheus is again scraping the host and its node-exporter target is healthy.
- Restic backup, verification, and restore-test timers are enabled.
- The latest successful backup is within the accepted freshness threshold.
- A backup can be listed from the repository.

An empty Prometheus alert list is not proof of recovery. Confirm that Prometheus
is actively scraping the recovered host and that the relevant targets are
healthy.

Rollback choices differ by failure type:

- A failed NixOS generation can usually be rolled back from the boot menu or
  with `nixos-rebuild switch --rollback`.
- A bad application configuration or data restore requires restoring the
  affected service data from a known-good backup.
- A failed SOPS recipient replacement requires restoring the previous recipient
  configuration and secret files before deploying again.

Record the recovery outcome, the backup snapshot used, and any configuration or
secret changes in the incident notes.
