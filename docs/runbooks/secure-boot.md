# Secure Boot with Lanzaboote

Enables UEFI Secure Boot on `navi` with [Lanzaboote](https://github.com/nix-community/lanzaboote/tree/v1.2.0/docs) (v1.2.0). The module is `modules/features/secure-boot.nix`; `navi` turns it on with `modules.features.secureBoot.enable`. `oryx` stays on GRUB ([Oryx](#oryx)).

Run every command on `navi` itself. Plan about an hour and keep a NixOS installer USB within reach until the last step is done.

## What changes

| Before | After |
|---|---|
| GRUB (`boot.nix`) loads kernel and initrd from `/boot/kernels` | Signed systemd-boot loads one signed unified image per generation from `/boot/EFI/Linux` |
| Firmware does not check what it boots | Firmware boots only images signed with keys you created and enrolled |
| Nothing to protect | Signing key lives in `/var/lib/sbctl`, root-readable, outside the Nix store and the repository |

What it does not do: there is no disk encryption on `navi`. Anyone with the disk can read it, and anyone who gets into the firmware setup can switch Secure Boot off. Set a firmware administrator password at the end ([Step 8](#step-8-finish)). Lanzaboote's own [security requirements](https://github.com/nix-community/lanzaboote/blob/v1.2.0/docs/explanation/security-requirements.md) recommend both a firmware password and full-disk encryption.

## Order matters

The merge, not the firmware change, is the dangerous step. `system.autoUpgrade` on `navi` runs `switch` daily at 04:00 from `main`. If the pull request merges before the keys exist, the bootloader install fails, the upgrade stops, and the machine stays on its old generation. That is safe and loud, but avoidable. Do Step 1 and Step 2 before merging.

## Step 0: Preflight

```bash
cat /sys/class/dmi/id/board_vendor /sys/class/dmi/id/board_name   # you need this in Step 5
df -h /boot                                                      # want at least 1 GiB free
findmnt -no SOURCE /boot                                         # the ESP device
sudo efibootmgr -v                                               # note the current boot entries
bootctl status | grep -i 'secure boot'                           # expect: disabled
```

Each generation is one unified image of roughly the kernel plus initrd size. Ten generations are kept (`configurationLimit`). If `/boot` is under 1 GiB free, clean up first: GRUB leftovers in `/boot/kernels` can be removed after Step 4 succeeds.

## Step 1: Create the keys

```bash
sudo nix shell nixpkgs#sbctl -c sbctl create-keys
sudo ls -l /var/lib/sbctl          # keys/ and GUID, root only
```

Back them up offline. Losing them means you can no longer sign new generations and have to enrol new keys.

```bash
sudo tar -C /var/lib -cz sbctl | age -r <your age public key> > sbctl-keys.tar.gz.age
```

Move the file to storage that is not this machine. Never commit it or the keys. The repository rules in `AGENTS.md` forbid committing anything under `secrets/` and `*.age`.

## Step 2: Build the bootloader, nothing else

Merge the pull request, then:

```bash
sudo nixos-rebuild boot --flake github:aljam/nixlab#navi
```

`boot` installs the new bootloader and generation for the next boot and does not activate anything in the running system. Then:

```bash
sudo sbctl verify
```

Expect `signed` for `/boot/EFI/systemd/systemd-bootx64.efi`, `/boot/EFI/BOOT/BOOTX64.EFI` and every `/boot/EFI/Linux/nixos-generation-*.efi`. Old GRUB files and anything named `kernel-*` show `not signed`. That is expected, and firmware will refuse them once Secure Boot is on ([Lanzaboote docs](https://github.com/nix-community/lanzaboote/blob/v1.2.0/docs/getting-started/prepare-your-system.md)).

## Step 3: Point the firmware at systemd-boot

Lanzaboote installs files to the ESP but does not create a firmware boot entry, so the firmware may keep booting the old GRUB entry. Create one:

```bash
ESP=$(findmnt -no SOURCE /boot)
DISK=/dev/$(lsblk -no PKNAME "$ESP")
PART=$(cat /sys/class/block/$(basename "$ESP")/partition)
sudo efibootmgr --create --disk "$DISK" --part "$PART" \
  --label "NixOS Secure Boot" --loader '\EFI\systemd\systemd-bootx64.efi'
sudo efibootmgr -v        # new entry should be first in BootOrder
```

## Step 4: Boot it with Secure Boot still off

```bash
systemctl reboot
```

After the reboot:

```bash
bootctl status | head -20          # Boot loader: systemd-boot; Secure Boot: disabled
uname -r                           # CachyOS kernel
cat /sys/kernel/security/lockdown  # want: [none] integrity confidentiality
systemctl --failed
```

This is the real test that Lanzaboote's stub boots the CachyOS kernel. If it does not, pick the previous generation from the GRUB entry in the firmware boot menu (F8, F11 or F12 depending on the board) and stop here; nothing has been enrolled yet.

The lockdown line matters. If it shows `[integrity]` or `[confidentiality]` after Step 7, the kernel refuses unsigned modules, and the VirtualBox host modules from the desktop role would not load. The CachyOS config is expected to leave lockdown off. Check it, do not assume it.

## Step 5: Enter Setup Mode in the firmware

```bash
systemctl reboot --firmware-setup
```

Goal: remove the factory Platform Key so the firmware accepts new keys ("Setup Mode"). Menu names differ by vendor. Use the board name from Step 0.

| Vendor | Where to look |
|---|---|
| ASUS | Boot (or Advanced, Boot) > Secure Boot. Set Secure Boot Mode to Custom if offered, then Key Management > Clear Secure Boot keys, or Reset to Setup Mode ([ASUS FAQ](https://www.asus.com/ca-en/support/faq/1049829/), [ASUS FAQ](https://www.asus.com/us/support/faq/1057025/)) |
| MSI | Settings > Security > Secure Boot. Set Secure Boot Mode to Custom, disable "Provision Factory Default keys", then "Delete all Secure Boot variables" ([Lanzaboote issue 481](https://github.com/nix-community/lanzaboote/issues/481)). Also check the Image Execution Policy ([sbctl issue 181](https://github.com/Foxboron/sbctl/issues/181)) |
| Gigabyte | Boot > Secure Boot > Secure Boot Mode: Custom > Key Management > Reset to Setup Mode. Not verified for desktop boards |
| ASRock | Security > Secure Boot, Custom mode, Key Management. Not verified |

Rules that apply on every board:

- Prefer "Reset to Setup Mode" or deleting only the Platform Key. Avoid "Clear All Secure Boot Keys" and "Erase all Secure Boot settings" where a narrower option exists, because they can drop the forbidden-signature database (dbx) ([Lanzaboote docs](https://github.com/nix-community/lanzaboote/blob/v1.2.0/docs/getting-started/enable-secure-boot.md)). Several boards clear dbx anyway; [Step 7](#step-7-verify) checks and repairs that.
- Leave Secure Boot itself not yet enforcing. With no Platform Key, firmware shows Secure Boot as inactive or in Setup Mode. That is correct.
- Save and exit (F10). Make sure the firmware still boots the "NixOS Secure Boot" entry. It will, because nothing is enforced in Setup Mode.

## Step 6: Enrol your keys

Booted back into NixOS:

```bash
sudo sbctl status                      # Setup Mode must say Enabled
sudo sbctl enroll-keys --microsoft
```

`--microsoft` keeps the Microsoft keys so firmware-level option ROMs, such as some graphics cards, still load. Add `--firmware-builtin` as well if the firmware shipped with vendor keys you want to keep for vendor-signed updates ([Lanzaboote docs](https://github.com/nix-community/lanzaboote/blob/v1.2.0/docs/getting-started/enable-secure-boot.md)). If `sbctl status` does not show Setup Mode, return to Step 5.

## Step 7: Verify

Reboot into the firmware setup again (`systemctl reboot --firmware-setup`) and make sure Secure Boot is enabled. On ASUS boards that usually means OS Type "Windows UEFI Mode" ([Lanzaboote docs](https://github.com/nix-community/lanzaboote/blob/v1.2.0/docs/getting-started/enable-secure-boot.md)). Save and exit, then:

```bash
bootctl status | grep -i 'secure boot'   # want: enabled (user)
sudo sbctl status                        # Installed, Setup Mode disabled, Secure Boot enabled
cat /sys/kernel/security/lockdown        # still [none]?
ls -l /sys/firmware/efi/efivars/dbx-*    # size well above a few dozen bytes
fwupdmgr security                        # fwupd is enabled on desktops; HSI summary
```

If `dbx` is tiny, the firmware dropped the revocation list. In that case use `fwupdmgr get-devices` and `fwupdmgr update` to look for a UEFI dbx update, or restore factory keys in the firmware and repeat Step 5.

Lanzaboote signs the fwupd EFI application with the same key, so firmware updates through fwupd continue to work ([Lanzaboote module](https://github.com/nix-community/lanzaboote/blob/v1.2.0/nix/modules/lanzaboote.nix)). The first firmware update after enabling Secure Boot is not tested here. Run one while you are at the machine.

## Step 8: Finish

- Set a firmware administrator password in the setup menu. Without one, Secure Boot is a switch anyone at the keyboard can turn off.
- Remove the old GRUB entry from the firmware: `sudo efibootmgr -v`, then `sudo efibootmgr -B -b <number>` for the GRUB entry only.
- When you are sure of the new setup, delete the GRUB leftovers to free the ESP: back it up first (`sudo tar -C /boot -cf ~/esp-backup.tar .`), then remove `/boot/kernels` and `/boot/EFI/NixOS-boot`.
- Update `docs/hosts/navi.md` if anything here differed on your board, in particular the menu names.

## If something goes wrong

Source: [Lanzaboote troubleshooting](https://github.com/nix-community/lanzaboote/blob/v1.2.0/docs/explanation/troubleshooting.md).

| Symptom | Action |
|---|---|
| New generation does not boot | Pick an older generation in the systemd-boot menu |
| Firmware says the image is invalid or shows a security violation | Open the firmware setup and turn Secure Boot off. The machine then boots normally. Check `sbctl verify`, then re-enable |
| Cannot boot at all | Boot the NixOS installer USB with Secure Boot off, mount root and `/boot`, `nixos-enter`, `nixos-rebuild boot --flake github:aljam/nixlab#navi` |
| `nixos-rebuild` fails with a key error | `/var/lib/sbctl` is missing or incomplete. Restore it from the backup. If it is gone, create new keys, rebuild, then repeat Steps 5 and 6 |
| ESP full | `sudo nix-env -p /nix/var/nix/profiles/system --delete-generations +5`, rebuild, or lower `configurationLimit` |
| `sbctl enroll-keys` refuses | Firmware is not in Setup Mode. Repeat Step 5 |

## Turning it off again

Disable Secure Boot in the firmware first. Then set `modules.features.secureBoot.enable = false` for `navi`, rebuild, and GRUB comes back from `boot.nix`. Clean stale files from `/boot/EFI/Linux` afterwards, after backing up the ESP ([Lanzaboote docs](https://github.com/nix-community/lanzaboote/blob/v1.2.0/docs/how-to-guides/disable-secure-boot.md)). The keys in `/var/lib/sbctl` can stay.

## Oryx

`oryx` imports the module through the desktop role but does not enable it. System76 Open Firmware has only a minimal Secure Boot interface, and upstream describes it as intended to let Windows installation checks pass and not to be relied on for security ([firmware-open UEFI notes](https://github.com/system76/firmware-open/blob/master/docs/uefi.md)). The exact Oryx Pro model and firmware version are not recorded in this repository. Check the firmware menu on that laptop first. Once it offers key management, flip one line in `hosts/oryx/configuration.nix` and repeat this runbook.
