# Code review: desktop hardware additions (2026-12-04)

Revision reviewed: `934710b` (`main`, "simplify(updates): remove Renovate, keep updates.yml and Dependabot (#952)").

Review order follows `AGENTS.md`: security first, then KISS, then DRY. Scope: the owner asked to add `fwupd`, `fprintd`, `poweralertd`, `brightnessctl` and `playerctl` to the desktops, check that WirePlumber is installed, and set up Lanzaboote Secure Boot with a walkthrough for the firmware settings. This review covers what already existed, what each addition needs, and the problems found on the way. Each change has its own draft pull request so one revert undoes one concern.

## Summary

| ID | Severity | Type | Title | Status |
| --- | --- | --- | --- | --- |
| F1 | MEDIUM | Security | Secure Boot: key handling, upgrade ordering and untested kernel stub | Draft [#960](https://github.com/aljam/nixlab/pull/960) for `navi`, stacked draft [#965](https://github.com/aljam/nixlab/pull/965) for `oryx`. Merge each after `sbctl create-keys` has run on that host |
| F2 | MEDIUM | Correctness | `fprintd` requested for hardware that has no reader | Closed: `lsusb` on `oryx` shows no fingerprint device ([#959](https://github.com/aljam/nixlab/pull/959)) |
| F3 | LOW | KISS | `fwupd` lived in the System76 hardware module, so `navi` had none | Draft [#957](https://github.com/aljam/nixlab/pull/957) |
| F4 | LOW | KISS | `poweralertd` has no notification daemon in the Hyprland session and overlaps Plasma alerts | Draft [#958](https://github.com/aljam/nixlab/pull/958) |
| F5 | INFO | Correctness | WirePlumber and UPower are already enabled | No change needed |
| F6 | LOW | Correctness | `tests/power-profiles.nix` never evaluates its assertions | Open, not in these pull requests |
| F7 | MEDIUM | Correctness | Hyprland key bindings use `$mainMod`, which is never defined | Open, unverified at runtime |
| F8 | LOW | Documentation | `KG-01` and `FLAKE.md` say `pulsemeeter` is missing from `flake.lock` | Open |

## F1. MEDIUM: Secure Boot

- Evidence: `modules/features/boot.nix` enables GRUB for every host. `system.autoUpgrade` on both desktops pulls `main` at 04:00 and runs `switch` ([Updates](../UPDATES.md)). Both use the CachyOS kernel (`pkgs.cachyosKernels.linuxPackages-cachyos-latest`). Neither disk is encrypted.
- Impact:
  - Signing keys live in `/var/lib/sbctl`, readable by root. That is the design of Lanzaboote, and with no disk encryption Secure Boot protects the boot chain, not the data. [Lanzaboote's security requirements](https://github.com/nix-community/lanzaboote/blob/v1.2.0/docs/explanation/security-requirements.md) recommend a firmware password and full-disk encryption.
  - If the change merges before `sbctl create-keys` runs on `navi`, the nightly upgrade fails at the bootloader step. The machine stays on its old generation.
  - The Lanzaboote stub has not been booted with the CachyOS kernel. The kernel config has `CONFIG_EFI_STUB=y` and lockdown does not appear to be forced on, so unsigned modules such as VirtualBox should still load, but that needs a boot to confirm.
  - Lanzaboote installs files but creates no firmware boot entry, so the firmware can keep booting stale GRUB.
  - `oryx` runs System76 Open Firmware, whose Secure Boot interface upstream says [should not be relied on for security](https://github.com/system76/firmware-open/blob/master/docs/uefi.md). The model is an Oryx Pro oryp11 (confirmed with `dmidecode`). Its NVIDIA modules are unsigned, and `hardware.system76.firmware-daemon` stages firmware updates as an EFI program that may not boot under custom keys.
- Fix ([#960](https://github.com/aljam/nixlab/pull/960)): a `modules.features.secureBoot.enable` feature, enabled on `navi` in [#960](https://github.com/aljam/nixlab/pull/960) and on `oryx` in the stacked [#965](https://github.com/aljam/nixlab/pull/965), so each host changes in its own pull request. The runbook creates the keys before the merge, boots signed systemd-boot with Secure Boot still off to test the stub, and only then enrols keys. A new evaluation check, `secure-boot`, asserts the boot stack is consistent and the keys are not in the Nix store.
- Left open: disk encryption, firmware password (a manual step).

## F2. MEDIUM: `fprintd` without a reader

- Evidence: the [ArchWiki page for Oryx Pro 6 to 8](https://wiki.archlinux.org/title/System76_Oryx_Pro) marks the fingerprint reader as absent. `lsusb` on `oryx` listed only root hubs, a Chicony camera and the Intel Bluetooth adapter.
- Impact: harmless if no reader exists (PAM falls through to the password). `services.fprintd` also turns on fingerprint authentication for `sudo`, the login manager and the lock screen, which lowers the bar for anyone who can lift a print.
- Fix: none. [#959](https://github.com/aljam/nixlab/pull/959) was closed because no reader exists. Revisit only if a USB fingerprint reader is added.

## F3. LOW: `fwupd` placement

- Evidence: `services.fwupd.enable` was set only in `modules/hardware/system76-laptop.nix`. An evaluation of both hosts showed `navi` without it.
- Impact: `navi` receives no firmware updates through LVFS, including dbx updates, which matter once Secure Boot is on.
- Fix ([#957](https://github.com/aljam/nixlab/pull/957)): enable it once in `modules/roles/desktop-node.nix` and remove it from the hardware module. The same pull request adds `brightnessctl` and `playerctl` to both desktops. This touches both hosts because the role is shared. `oryx` gains no new service.

## F4. LOW: `poweralertd`

- Evidence: `poweralertd` needs UPower and a notification daemon. Plasma provides both. `users/aljam/modules/desktop/hyprland-rice.nix`, the only file that would run `mako`, is imported nowhere (also noted in the [KISS and DRY review](2026-12-04-kiss-dry-review.md)).
- Impact: alerts show in Plasma. In a Hyprland session they go nowhere. Under Plasma, PowerDevil already warns about low battery on `oryx`, so internal battery alerts may appear twice.
- Fix ([#958](https://github.com/aljam/nixlab/pull/958)): one line in `users/aljam/home-gui.nix`. Adding a notification daemon for Hyprland is a separate pull request.

## F5. INFO: Already present

- WirePlumber: `modules/features/audio.nix` enables PipeWire, and `services.pipewire.wireplumber.enable` defaults to that. An evaluation of both hosts confirmed it. No change.
- UPower: the Plasma module sets `services.upower.enable = config.powerManagement.enable`. Both hosts evaluate to true. No change.

## F6. LOW: Vacuous check

- Evidence: `tests/power-profiles.nix` defines a `checks` list whose `throw` calls would catch an unsupported profile, but nothing references `checks`. The derivation is only `touch $out`, so the check cannot fail.
- Impact: the `power-profiles` row in [Testing and CI](../TESTING-AND-CI.md) overstates what it proves.
- Fix: force the list, for example with `assert lib.all (x: x) checks;` before `runCommand`, after confirming that both hosts pass. Not included here. The new `tests/secure-boot.nix` forces its assertion.

## F7. MEDIUM: Undefined `$mainMod`

- Evidence: `users/aljam/modules/desktop/hyprland.nix` uses `$mainMod` in every key binding. `rg 'mainMod'` finds no definition anywhere in the repository.
- Impact: with no definition, Hyprland most likely treats `$mainMod` as literal text and rejects the bindings. This is a static finding, not tested in a running session. There are also no brightness or media-key bindings, so `brightnessctl` and `playerctl` from [#957](https://github.com/aljam/nixlab/pull/957) are available on the command line only.
- Fix: add `"$mainMod" = "SUPER";` to the Hyprland settings, and optionally `XF86` bindings. Separate pull request.

## F8. LOW: Stale `pulsemeeter` claim

- Evidence: `flake.lock` on `main` contains a `pulsemeeter` node, and the root inputs list it. `KNOWN-GAPS.md` (KG-01), `FLAKE.md`, `UPDATES.md`, `TROUBLESHOOTING.md`, `DEPLOYMENT.md`, `TESTING-AND-CI.md` and `ARCHITECTURE.md` still say it is absent.
- Impact: the documentation misleads, and the stated cause of the FlakeHub publish failure should be rechecked. [#960](https://github.com/aljam/nixlab/pull/960) updates the lock-node count in `FLAKE.md` only.
- Fix: verify the claim against the FlakeHub workflow, then close KG-01 and remove the stale sentences.

## Validation

- Every pull request was evaluated in a sandbox without root or KVM: `nix eval` of the affected `nixosConfigurations` (navi and oryx) for the options each change sets, and `nix fmt` with no diff.
- [#960](https://github.com/aljam/nixlab/pull/960) also built the new check and confirmed that it fails when GRUB is forced on or a key path is in the Nix store. With the revision hash neutralised, the `oryx` system derivation is identical before and after.
- `nix flake check`, full system builds, VM tests and any boot test were not run in full here. CI covers them.
- This document only describes. It changes no Nix file.

## Rollback

Revert the squash commit. Documentation only.
