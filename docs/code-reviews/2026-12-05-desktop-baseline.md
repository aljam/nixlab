# Code review: desktop baseline (2026-12-05)

Revision reviewed: `ddf9afe` (`main`, "fix(opencode): disable the response-header timeout for Inkling (#975)").

Review order follows `AGENTS.md`: security first, then KISS, then DRY. The question was which firmware, power, lock and
backup settings the desktops (`navi`, `oryx`) are missing. Most are already there. This review checks each one and
records the two real gaps. No Nix file changes, because neither gap has a fix I can test from here.

## Summary

| ID | Severity | Type | Title | Status |
| --- | --- | --- | --- | --- |
| F1 | MEDIUM | Security gap | Desktop disks and swap are not encrypted | Recorded as KG-38 |
| F2 | LOW | Dead configuration | Hyprland idle lock exists only in an unreferenced module | Recorded as KG-39 |
| F3 | INFO | Already covered | Microcode, firmware updates, `/home` backup | No change |
| F4 | INFO | Not needed | Lid policy, Wake-on-LAN, hibernation | No change, documented in `oryx.md` |

## F1. Disks are not encrypted

- Evidence: no `luks` or `randomEncryption` anywhere under `hosts/` or `modules/`. `navi` and `oryx` use Btrfs, a vfat
  boot partition and a plain swap partition. `docs/runbooks/secure-boot.md` already says there is no disk encryption.
  Lanzaboote protects the boot chain, not the data.
- Impact: a lost or stolen `oryx` exposes `/home`, and the local Restic repository of the `/home` backup is on the
  same disk.
- Why no change: LUKS cannot be added to an existing Btrfs root from a flake change. It is a reinstall, and the
  repository has no `disko-config.nix` for the desktops. Faking it with a half-declared `boot.initrd.luks` entry could
  leave a machine that does not boot.
- Fix: KG-38 records it with a recommendation. The `oryx` page now says why hibernation stays off: a hibernation image
  would write memory to an unencrypted swap partition.

## F2. The idle lock is not enabled

- Evidence: `hypridle` and `hyprlock` are set in `users/aljam/modules/desktop/hyprland-rice.nix`, which nothing
  imports (the 2026-12-04 KISS and DRY review already lists it as unreferenced). `nix eval` of
  `home-manager.users.aljam.services.hypridle.enable` and `programs.hyprlock.enable` returns `false` on both desktops.
  `modules/features/hyprland.nix` sets `security.pam.services.hyprlock`, but nothing installs or starts `hyprlock`, and the
  active `hyprland.nix` has no lock binding.
- Impact: a Hyprland session does not lock on idle. A Plasma session uses KDE's own defaults, which this repository
  does not declare and I could not check.
- Why no change: the fix is a small module plus a decision (which session is the daily one, and whether `hypridle`
  should also run inside Plasma, because the Home Manager service follows `graphical-session.target`). A wrong lock
  command locks a screen that cannot be unlocked, and I cannot test a graphical session here.
- Fix: KG-39 records it with both options.
  existed; that was wrong, it exists only in the unreferenced file.

## F3. Already covered

| Suggestion | Where it already is | Evidence |
| --- | --- | --- |
| CPU microcode | `hosts/*/hardware-configuration.nix` | `nix eval` gives `hardware.cpu.amd.updateMicrocode = true` on `navi` and `hardware.cpu.intel.updateMicrocode = true` on `oryx`, `r730`, `r730xd` and `r820`. `hardware.enableRedistributableFirmware` is `true` on all five |
| Firmware updates | `modules/roles/desktop-node.nix` | `services.fwupd.enable = true` |
| Backup of user state | `modules/roles/desktop-node.nix` | `restic-backup` job `home-directories` for `/home` |

## F4. Not worth adding

- Lid policy: `systemd-logind` suspends on lid close by default. Writing the default down in Nix adds a line that
  changes nothing.
- Wake-on-LAN: no host needs it. An option nobody sets is code to maintain.
- Hibernation: see F1.

## Validation

- Docs only: `docs/KNOWN-GAPS.md` (two entries, ranking renumbered, open-questions row), `docs/README.md` (range
  now KG-01 to KG-39), `docs/runbooks/secure-boot.md` and `docs/hosts/oryx.md` (one link each).
- Relative links and heading anchors in `docs/` resolve.
- The ranking table keeps its order: KG-38 follows KG-34 (Medium, Certain, L) and KG-39 follows KG-21 (Low, Certain, S).
