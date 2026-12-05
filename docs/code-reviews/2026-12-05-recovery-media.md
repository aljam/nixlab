# Code review: recovery media workflow (2026-12-05)

Revision reviewed: `ddf9afe` (`main`, "fix(opencode): disable the response-header timeout for Inkling (#975)").

Review order follows `AGENTS.md`: security first, then KISS, then DRY. One concern: `docs/RECOVERY.md` covers
SOPS and PostgreSQL recovery but never says how to boot a machine that cannot start.

## Summary

| ID | Severity | Type | Title | Status |
| --- | --- | --- | --- | --- |
| F1 | MEDIUM | Missing procedure | No documented path from bare metal to a rebuilt host | Fixed in this PR |
| F2 | MEDIUM | Data-loss hazard | `disko` config of `r730xd` and `r730` erases the pool that holds `/` and the data | Warned in this PR |

## F1. MEDIUM: No documented path from bare metal

- Evidence: [`HOST-ONBOARDING.md`](../HOST-ONBOARDING.md#first-installation-not-documented) and
  [KG-27](../KNOWN-GAPS.md#kg-27-deploy-tooling-gaps) record that first installation is undocumented.
- Fix: add a short "Recovery media" section to `RECOVERY.md`: write the installer image, boot it, mount or recreate
  the disks, restore the SSH host key, run `nixos-install --flake`, then verify. SOPS, backups and Secure Boot
  link to their owning pages instead of repeating them.
- The section says plainly that the flow has not been run end to end on these hosts. KG-27 stays open.

## F2. MEDIUM: Disko can erase the media pool

- Evidence: `hosts/r730xd/disko-config.nix` lists 24 disks in `mediapool`, which holds `/` and `/mnt/media`.
  `hosts/r730/disko-config.nix` does the same for `r730pool`. `disko --mode destroy,format,mount` erases every listed disk.
- Impact: someone following a generic NixOS install guide on a host whose pool is still healthy loses the data. All Restic
  repositories are local to the host they protect ([KG-04](../KNOWN-GAPS.md#kg-04-all-restic-repositories-are-local-to-the-host-they-protect)),
  so the backups go with it.
- Fix: the section separates "disks intact, do not format" from "disks replaced", and names the destructive modes.

## Not changed

- `KNOWN-GAPS.md` is left alone. KG-27 stays open until someone runs the flow on hardware.
- No Nix file changes. The section describes `packages.x86_64-linux.installer-iso`, added by a separate PR, and should
  merge after it.

## Validation

- Every relative link and anchor in the changed files resolves.
- Not run: the install flow itself.

## Rollback

Revert the squash commit.
