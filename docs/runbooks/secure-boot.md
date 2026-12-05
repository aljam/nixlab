# Secure Boot with Lanzaboote

Enables UEFI Secure Boot on the desktops with [Lanzaboote](https://github.com/nix-community/lanzaboote/tree/v1.2.0/docs) (v1.2.0). The module is `modules/features/secure-boot.nix`; `navi` and `oryx` each turn it on with `modules.features.secureBoot.enable`. `oryx` runs System76 Open Firmware, which has its own menu and caveats ([Oryx](#oryx)).

Run every command on the host you are converting, one host at a time. Do `navi` first, then `oryx`. Plan about an hour per host and keep a NixOS installer USB within reach until the last step is done.

## What changes

| Before | After |
|---|---|
| GRUB (`boot.nix`) loads kernel and initrd from `/boot/kernels` | Signed systemd-boot loads one signed unified image per generation from `/boot/EFI/Linux` |
| Firmware does not check what it boots | Firmware boots only images signed with keys you created and enrolled |
| Nothing to protect | Signing key lives in `/var/lib/sbctl`, root-readable, outside the Nix store and the repository |

What it does not do: there is no disk encryption on either desktop ([KG-38](../KNOWN-GAPS.md#kg-38-desktop-disks-are-not-encrypted)). Anyone with the disk can read it, and anyone who gets into the firmware setup can switch Secure Boot off. Set a firmware administrator password at the end ([Step 8](#step-8-finish)). Lanzaboote's own [security requirements](https://github.com/nix-community/lanzaboote/blob/v1.2.0/docs/explanation/security-requirements.md) recommend both a firmware password and full-disk encryption.

## Order matters

The merge, not the firmware change, is the dangerous step. `system.autoUpgrade` on each desktop runs `switch` daily at 04:00 from `release`, which CI moves to each `main` commit that passes ([Updates](../UPDATES.md)). If the change for a host merges before that host has its keys, the bootloader install fails, the upgrade stops, and the machine stays on its old generation. That is safe and loud, but avoidable. Do Step 1 on the host before its pull request merges.

## Step 0: Preflight

```bash
cat /sys/class/dmi/id/board_vendor /sys/class/dmi/id/board_name   # you need this in Step 5
df -h /boot                                                      # want at least 1 GiB free
findmnt -no SOURCE /boot                                         # the ESP device
sudo nix run nixpkgs#efibootmgr -- -v                            # note the current boot entries
sudo bootctl status | grep -i 'secure boot'                      # expect: disabled
```

`efibootmgr` is not installed on the desktops, so these commands borrow it from nixpkgs. `bootctl` needs root to read the ESP.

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
sudo nixos-rebuild boot --flake "github:aljam/nixlab#$(hostname)"
```

`boot` installs the new bootloader and generation for the next boot and does not activate anything in the running system. `sbctl` is not on `PATH` until that generation is booted, so call it through the new system profile:

```bash
sudo /nix/var/nix/profiles/system/sw/bin/sbctl verify
```

Expect `signed` for `/boot/EFI/systemd/systemd-bootx64.efi`, `/boot/EFI/BOOT/BOOTX64.EFI` and every `/boot/EFI/Linux/nixos-generation-*.efi`. Old GRUB files and anything named `kernel-*` show `not signed`. That is expected, and firmware will refuse them once Secure Boot is on ([Lanzaboote docs](https://github.com/nix-community/lanzaboote/blob/v1.2.0/docs/getting-started/prepare-your-system.md)).

## Step 3: Point the firmware at systemd-boot

Lanzaboote installs files to the ESP but does not create a firmware boot entry, so the firmware may keep booting the old GRUB entry. List the entries first:

```bash
sudo nix run nixpkgs#efibootmgr -- -v
```

If a line already points at `\EFI\SYSTEMD\SYSTEMD-BOOTX64.EFI`, an older systemd-boot install left an entry (both desktops have one called "Linux Boot Manager": `Boot0001` on `navi`, `Boot0005` on `oryx`). Do not create a second one. Put it first and keep every other entry after it, using the numbers from your own listing. On `navi` that is:

```bash
sudo nix run nixpkgs#efibootmgr -- -o 0001,0000,0002
```

On `oryx`, whose list also holds firmware entries, it is `-o 0005,0004,0000,0001,0002,0003,0006`.

If no line points there, create one:

```bash
ESP=$(findmnt -no SOURCE /boot)
DISK=/dev/$(lsblk -no PKNAME "$ESP")
PART=$(cat /sys/class/block/$(basename "$ESP")/partition)
sudo nix run nixpkgs#efibootmgr -- --create --disk "$DISK" --part "$PART" \
  --label "NixOS Secure Boot" --loader '\EFI\systemd\systemd-bootx64.efi'
sudo nix run nixpkgs#efibootmgr -- -v   # new entry should be first in BootOrder
```

## Step 4: Boot it with Secure Boot still off

```bash
systemctl reboot
```

After the reboot:

```bash
sudo bootctl status | head -20          # Boot loader: systemd-boot; Secure Boot: disabled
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
| ASUS | Boot > Secure Boot (some boards: Security > Secure Boot). Set OS Type to Windows UEFI mode first: Secure Boot Mode (Standard or Custom) only appears then, and Key Management only appears with Custom ([ASUS boot features](https://dlcdnet.asus.com/pub/ASUS/mb/LGA1155/MAXIMUS_V_EXTREME/DE119_ASUS_Exclusive_Boot_Features_ROG.pdf)). Then Key Management > Clear Secure Boot Keys, or Reset To Setup Mode, and confirm. Verified on navi: with OS Type on Windows UEFI mode and no Standard/Custom entry visible, Clear Secure Boot Keys left PK Management empty (Setup Mode), and `sudo sbctl enroll-keys --microsoft` followed by a reboot turned Secure Boot on (`bootctl` reports `enabled (user)`). Do all of it in one firmware session, without saving in between: with OS Type on Windows UEFI mode and the factory keys still present the board enforces Secure Boot. State then reads Setup ([ASUS FAQ](https://www.asus.com/ca-en/support/faq/1049829/), [ASUS FAQ](https://www.asus.com/us/support/faq/1057025/), [sbctl ASUS example](https://github.com/Foxboron/sbctl/blob/master/docs/workflow-example.md)). If neither option exists, delete the Platform Key under PK Management ([Lanzaboote docs](https://github.com/nix-community/lanzaboote/blob/v1.2.0/docs/getting-started/enable-secure-boot.md)) |
| MSI | Settings > Security > Secure Boot. Set Secure Boot Mode to Custom, disable "Provision Factory Default keys", then "Delete all Secure Boot variables" ([Lanzaboote issue 481](https://github.com/nix-community/lanzaboote/issues/481)). Also check the Image Execution Policy ([sbctl issue 181](https://github.com/Foxboron/sbctl/issues/181)) |
| Gigabyte | Boot > Secure Boot > Secure Boot Mode: Custom > Key Management > Reset to Setup Mode. Not verified for desktop boards |
| ASRock | Security > Secure Boot, Custom mode, Key Management. Not verified |
| System76 Open Firmware (`oryx`) | See [Oryx](#oryx) |

Rules that apply on every board:

- Prefer "Reset to Setup Mode" or deleting only the Platform Key. Avoid "Clear All Secure Boot Keys" and "Erase all Secure Boot settings" where a narrower option exists, because they can drop the forbidden-signature database (dbx) ([Lanzaboote docs](https://github.com/nix-community/lanzaboote/blob/v1.2.0/docs/getting-started/enable-secure-boot.md)). Several boards clear dbx anyway; [Step 7](#step-7-verify) checks and repairs that.
- A "Custom mode" switch on its own usually only turns signature checking off and does not enter Setup Mode ([sbctl manual](https://man.archlinux.org/man/sbctl.8)). Look for the key-deletion option as well.
- Leave Secure Boot itself not yet enforcing. With no Platform Key, firmware shows Secure Boot as inactive or in Setup Mode. That is correct.
- Save and exit (F10). Make sure the firmware still boots the "Linux Boot Manager" entry. It will, because nothing is enforced in Setup Mode.

## Step 6: Enrol your keys

Booted back into NixOS:

```bash
sudo sbctl status                      # Setup Mode must say Enabled
sudo sbctl enroll-keys --microsoft
```

Some firmware deletes only the Platform Key and keeps its own KEK and db variables. `sbctl enroll-keys` then stops with `File is immutable: /sys/firmware/efi/efivars/KEK-...` and `You need to chattr -i files in efivarfs` ([Arch Wiki](https://wiki.archlinux.org/title/Unified_Extensible_Firmware_Interface/Secure_Boot)). This happened on `oryx`. `chattr` is not installed, so run it through `nix shell`, using the two file names from the error, and enrol again:

```bash
sudo nix shell nixpkgs#e2fsprogs -c chattr -i \
  /sys/firmware/efi/efivars/KEK-8be4df61-93ca-11d2-aa0d-00e098032b8c \
  /sys/firmware/efi/efivars/db-d719b2cb-3d3a-4596-a3bc-dad00e67656f
sudo sbctl enroll-keys --microsoft
```

`--microsoft` keeps the Microsoft keys so firmware-level option ROMs, such as some graphics cards, still load. Add `--firmware-builtin` as well if the firmware shipped with vendor keys you want to keep for vendor-signed updates ([Lanzaboote docs](https://github.com/nix-community/lanzaboote/blob/v1.2.0/docs/getting-started/enable-secure-boot.md)). If `sbctl status` does not show Setup Mode, return to Step 5.

## Step 7: Verify

Reboot into the firmware setup again (`systemctl reboot --firmware-setup`) and make sure Secure Boot is enabled. On ASUS boards OS Type is already "Windows UEFI mode" from Step 5, so enrolling the keys in Step 6 turns enforcement on at the next boot ([Lanzaboote docs](https://github.com/nix-community/lanzaboote/blob/v1.2.0/docs/getting-started/enable-secure-boot.md)). On ASUS use `--microsoft` alone and skip `--firmware-builtin`: one [user report](https://discuss.cachyos.org/t/limine-and-secure-boot-step-by-step-instructions/32468) says it creates duplicate entries and a Secure Boot violation, which is not verified here. Save and exit, then:

```bash
sudo bootctl status | grep -i 'secure boot'   # want: enabled (user)
sudo sbctl status                        # Installed, Setup Mode disabled, Secure Boot enabled
cat /sys/kernel/security/lockdown        # still [none]?
ls -l /sys/firmware/efi/efivars/ | grep -i dbx   # must exist; about 14 KB after a current Microsoft update
fwupdmgr security                        # fwupd is enabled on desktops; HSI summary
```

If `dbx` is missing or tiny, the firmware dropped the revocation list. This happened on navi: ASUS "Clear Secure Boot Keys" removes dbx, and `sbctl enroll-keys` writes only PK, KEK and db, so nothing puts it back. Secure Boot still works without it, but revoked Microsoft-signed bootloaders would still be trusted. Repair it:

1. Try fwupd first. Releases from 2.1.9 on should offer a dbx update when the variable is absent ([fwupd issue 11057](https://github.com/fwupd/fwupd/issues/11057), [fix](https://github.com/fwupd/fwupd/pull/11063)):

   ```bash
   sudo fwupdmgr refresh --force
   sudo fwupdmgr get-devices | grep -A12 'UEFI dbx'
   sudo fwupdmgr update
   ```

2. If fwupd offers nothing, write Microsoft's update, which is signed with the Microsoft KEK that `--microsoft` enrolled. Pin a commit and check the hash:

   ```bash
   cd "$(mktemp -d)"
   curl -sLO https://raw.githubusercontent.com/microsoft/secureboot_objects/f75f97f6da5ca70ac23c7daf12cac069131601aa/PostSignedObjects/DBX/amd64/DBXUpdate.bin
   sha256sum DBXUpdate.bin   # 2089e3125e611376cb44326b5765674255443b2484f88de97251939d18055f68
   sudo nix shell nixpkgs#efitools -c efi-updatevar -a -f DBXUpdate.bin dbx
   ```

   The method comes from a [community post](https://www.reddit.com/r/archlinux/comments/1wykfgj/psa_if_you_enrolled_your_own_secure_boot_keys/). A write the firmware rejects changes nothing.

3. Recheck `ls -l /sys/firmware/efi/efivars/ | grep -i dbx`.

Writing dbx changes PCR 7, which matters only if a TPM is sealed to it.

Lanzaboote signs the fwupd EFI application with the same key, so firmware updates through fwupd continue to work ([Lanzaboote module](https://github.com/nix-community/lanzaboote/blob/v1.2.0/nix/modules/lanzaboote.nix)). The first firmware update after enabling Secure Boot is not tested here. Run one while you are at the machine.

## Step 8: Finish

- Set a firmware administrator password in the setup menu. Without one, Secure Boot is a switch anyone at the keyboard can turn off.
- Remove the old GRUB entry from the firmware: `sudo nix run nixpkgs#efibootmgr -- -v`, then `sudo nix run nixpkgs#efibootmgr -- -B -b <number>` for the GRUB entry only.
- Older systemd-boot installs can leave entries behind (both desktops have `/boot/loader/entries/nixos-generation-*.conf`). `sudo sbctl verify` lists anything unsigned. It will not boot with Secure Boot on, so remove those files once the new setup works (back up the ESP first, as below).
- When you are sure of the new setup, delete the GRUB leftovers to free the ESP: back it up first (`sudo tar -C /boot -cf ~/esp-backup.tar .`), then remove the GRUB boot entry with `sudo nix run nixpkgs#efibootmgr -- -B -b <number>` (the one pointing at `grubx64.efi`), `/boot/kernels`, `/boot/grub`, `/boot/EFI/NixOS-boot` and the old loader entries. Run the last one as `sudo sh -c 'rm -f /boot/loader/entries/nixos-generation-*.conf'`, because `/boot` is readable by root only and your shell cannot expand the `*`. Keep `/boot/EFI/nixos/kernel-*.efi`: Lanzaboote loads kernels from there, and they show as unsigned by design.
- Update `docs/hosts/<host>.md` if anything here differed on your board, in particular the menu names.

## If something goes wrong

Source: [Lanzaboote troubleshooting](https://github.com/nix-community/lanzaboote/blob/v1.2.0/docs/explanation/troubleshooting.md).

| Symptom | Action |
|---|---|
| New generation does not boot | Pick an older generation in the systemd-boot menu |
| Firmware says the image is invalid, shows a security violation, or on System76 firmware reports "no bootable device" | Open the firmware setup and turn Secure Boot off. The machine then boots normally. Check `sbctl verify`, then re-enable |
| Cannot boot at all | Boot the NixOS installer USB with Secure Boot off, mount root and `/boot`, `nixos-enter`, `nixos-rebuild boot --flake github:aljam/nixlab#<host>` |
| `nixos-rebuild` fails with a key error | `/var/lib/sbctl` is missing or incomplete. Restore it from the backup. If it is gone, create new keys, rebuild, then repeat Steps 5 and 6 |
| ESP full | `sudo nix-env -p /nix/var/nix/profiles/system --delete-generations +5`, rebuild, or lower `configurationLimit` |
| `sbctl enroll-keys` refuses | Firmware is not in Setup Mode. Repeat Step 5 |

## Turning it off again

Disable Secure Boot in the firmware first. Then set `modules.features.secureBoot.enable = false` for that host, rebuild, and GRUB comes back from `boot.nix`. Clean stale files from `/boot/EFI/Linux` afterwards, after backing up the ESP ([Lanzaboote docs](https://github.com/nix-community/lanzaboote/blob/v1.2.0/docs/how-to-guides/disable-secure-boot.md)). The keys in `/var/lib/sbctl` can stay.

## Oryx

`oryx` runs System76 Open Firmware, so Steps 5 to 7 use its menu instead of the table above. The rest of the procedure is identical.

Model: Oryx Pro `oryp11` (`sudo dmidecode -s system-version` reports `oryp11`; [specifications](https://system76.com/tech-docs/models/oryp11/specs/)). The installed firmware is `2025-11-11_f888628` (`cat /sys/class/dmi/id/bios_version`). The Secure Boot menu exists in Open Firmware releases from 2023-03-22 on, and the [feature matrix](https://github.com/system76/firmware-open/blob/968a6128248f0116fde9457248c334e65be9bd40/FEATURES.md) lists oryp11 firmware 2023-06-22. The changelog has no entry that removes or reworks the Secure Boot menu up to 2026-05-22, but it lists an unreleased GUI redesign, so labels may change in a later release. The 2023-07-10 release updated the dbx ([changelog](https://github.com/system76/firmware-open/blob/master/CHANGELOG.md)). If `bios_version` is older, update the firmware first.

Open the setup with ESC while booting, or `systemctl reboot --firmware-setup` ([System76 key table](https://system76.com/support/install-pop/)). The labels below come from the firmware source ([system76/edk2 pull request 38](https://github.com/system76/edk2/pull/38)) and may differ in a newer release:

| Step | Firmware menu | Then in NixOS |
|---|---|---|
| 5 | Secure Boot Configuration > "Delete System76 and Microsoft keys (Use your own)", then confirm. The firmware warns that Secure Boot stays off until you turn it on. On firmware `2025-11-11_f888628` this removed only the Platform Key | `sudo sbctl status` shows Setup Mode enabled, with the old KEK and db still listed as vendor keys |
| 6 | | The `chattr -i` step from [Step 6](#step-6-enrol-your-keys), then `sudo sbctl enroll-keys --microsoft` |
| 7 | Secure Boot Configuration > "Enable Secure Boot" and reboot | `bootctl status` shows `enabled (user)` |
| Recovery | Secure Boot Configuration > "Disable Secure Boot". "Restore System76 and Microsoft keys" returns to factory keys and removes yours | Boot normally, fix, repeat Step 7 |

Things specific to this machine:

- Upstream says the firmware's Secure Boot support is [intended to let Windows installation checks pass and should not be relied on for system security](https://github.com/system76/firmware-open/blob/master/docs/uefi.md). Own-key Secure Boot still stops casual replacement of boot files, but treat it as weaker than on a desktop board.
- Step 4 boots with Secure Boot off, so the firmware has not verified anything yet. The first boot with Secure Boot on in Step 7 is the first real test. A 2022 [issue report](https://github.com/system76/firmware-open/issues/111) described edk2 crashing on a signed systemd-boot before Secure Boot shipped. If that happens here, use "Disable Secure Boot" from the same menu and the machine boots as before.
- The NVIDIA driver (`hardware.nvidia`) is an out-of-tree module and is not signed. After Step 7 run `cat /sys/kernel/security/lockdown` (want `[none]`) and, once `services.xserver.videoDrivers` includes `nvidia`, `nvidia-smi`. If lockdown is on and the module is refused, disable Secure Boot again.
- Install any pending firmware update before Step 5, not after, so a flash cannot undo the key enrolment.
- `hardware.system76.firmware-daemon` stages firmware updates as an EFI program on the ESP. Whether the firmware accepts that program under your keys is not verified. Before running `system76-firmware-cli schedule`, disable Secure Boot in the menu, flash, then enable it again and check `sudo sbctl status`, because a flash may reset firmware variables. The fwupd EFI application is signed by Lanzaboote automatically.
- The firmware ships a dbx and reports it in its release notes ([changelog](https://github.com/system76/firmware-open/blob/968a6128248f0116fde9457248c334e65be9bd40/CHANGELOG.md)). On `oryx` the `dbx` variable was missing after the key deletion and enrolment, so run the `dbx` check in Step 7 and repair it if needed.
