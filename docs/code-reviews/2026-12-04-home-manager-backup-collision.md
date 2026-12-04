# Code review: Home Manager backup collision on desktops (2026-12-04)

Revision reviewed: `origin/main` after the Secure Boot merge (#966).

Review order follows `AGENTS.md`: security first, then KISS, then DRY. Scope: `systemctl --failed` on `oryx` listed `home-manager-aljam.service` after a reboot.

## Summary

| ID | Severity | Type | Title | Status |
| --- | --- | --- | --- | --- |
| H1 | MEDIUM | Correctness | A stale `.hm-backup` file makes the Home Manager service fail, so the user environment is not applied | Draft pull request, both desktops |

## H1. MEDIUM: backup collision

- Evidence: the journal on `oryx` reads `Existing file '/home/aljam/.gtkrc-2.0.hm-backup' would be clobbered by backing up '/home/aljam/.gtkrc-2.0'`, and the unit exits with status 1. `flake.nix` sets `home-manager.backupFileExtension = "hm-backup"` for every host, and `users/aljam/modules/desktop/rice-polish.nix` manages GTK settings, so Home Manager wants to own `~/.gtkrc-2.0`.
- Cause: some desktop program rewrites `~/.gtkrc-2.0` as a regular file. On the next activation Home Manager backs it up, finds the previous backup already in place and stops. This repeats every time the file is rewritten.
- Impact: none of the Home Manager changes in that generation reach the user until someone deletes the old backup by hand. The failure is silent apart from `systemctl --failed`.
- Fix (draft pull request): `home-manager.overwriteBackup = true;` in `modules/roles/desktop-node.nix`. The option exists in the locked Home Manager revision. It lets the new backup replace the old one, so the older copy is lost. Servers do not import this role and keep the old behaviour (`r730xd` evaluates to `false`).
- Left open: finding which program rewrites the file, and whether GTK settings should be set from the desktop instead.

## Validation

- `nix eval`: `home-manager.overwriteBackup` is `true` on `navi` and `oryx`, `false` on `r730xd`. `oryx` `toplevel.drvPath` evaluates.
- Not run: a boot or an activation with a colliding backup.
