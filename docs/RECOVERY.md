# Recovery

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
| Disks and data are intact, the system will not boot | Do not format anything. Mount the existing filesystems under `/mnt`. For ZFS, run `zpool import -f -R /mnt <pool>` then `zfs mount -a`. Mount the EFI partition at `/mnt/boot` (the servers also use `/boot2`) |
| Desktop or `r820`, disks replaced | Partition and mount to match `hosts/<host>/hardware-configuration.nix`. New disks have new UUIDs: run `nixos-generate-config --root /mnt`, then change the `fileSystems` and `swapDevices` entries in the repository in a separate PR |
| `r730` or `r730xd`, disks replaced | Recreate the pool layout from `hosts/<host>/disko-config.nix` with `nix run github:nix-community/disko -- --mode destroy,format,mount --flake .#<host>`, then restore data from backup ([Backups](BACKUPS.md#restoring-data)) |

Disko's `destroy` and `format` modes erase every disk named in `disko-config.nix`. On `r730xd` that is the 24-disk `mediapool`, which holds `/` and `/mnt/media`. On `r730` it is the `r730pool` disks. Never run disko against a host that still has a pool you want to keep.

### Install and verify

Restore the host's SSH host key to `/mnt/etc/ssh/ssh_host_ed25519_key` (mode `0600`, owned by root) before the first boot, because `sops-nix` derives the host's age identity from it. If the key is gone, follow [SOPS recovery](#sops-recovery) first. Without a working recipient the host cannot decrypt `aljam_password` and has no usable `aljam` login ([Host onboarding](HOST-ONBOARDING.md#first-installation-not-documented)).

```console
sudo nixos-install --flake .#<host> --no-root-passwd
```

On a Secure Boot desktop, install with Secure Boot off in the firmware and follow [Secure Boot](runbooks/secure-boot.md) afterwards. Then run [Post-recovery verification](#post-recovery-verification).

## PostgreSQL recovery

After restoring PostgreSQL, reload the service:

```console
sudo systemctl reload postgresql
```

Verify from `r730xd` with `sslmode=verify-full`, then confirm that the
Prometheus TLS certificate-expiry alert clears.

## Post-recovery verification

Check Prometheus and Alertmanager for active or pending alerts. Important
signals include node-exporter targets, filesystem capacity, failed units,
memory pressure, PostgreSQL TCP reachability, and PostgreSQL TLS certificate
expiry.
