# Code review: remove Renovate (2026-12-04)

Revision reviewed: `119e269` (`main`, "radio: name the station and track for playlists and OS media controls (#950)").

Review order follows `AGENTS.md`: security first, then KISS, then DRY. One concern: two tools were
configured to update `flake.lock`.

## Summary

| ID | Severity | Type | Title | Status |
| --- | --- | --- | --- | --- |
| F1 | MEDIUM | Security | Renovate `lockFileMaintenance` automerges the whole lock file with no required reviews | Fixed in this PR |
| F2 | LOW | DRY | Renovate and `updates.yml` both own `flake.lock`; Renovate and Dependabot both bump Actions | Fixed in this PR |

## F1. MEDIUM: Unreviewed automerge path

- Evidence: `renovate.json` set `lockFileMaintenance.automerge: true` with `automergeType: "pr"`. The
  rule that keeps `nixpkgs`, `home-manager` and others manual applies to dependency updates, not to
  lock-file maintenance, so it may not have protected them.
- Impact: if the Renovate app was installed, it could merge a lock refresh that bypasses the pull request
  body and the manual-input rules, and every host pulls `main` nightly through `system.autoUpgrade`.
- Fix: delete `renovate.json`. `updates.yml` is the single lock-file updater.

## F2. LOW: Overlapping tools

- Evidence: `docs/UPDATES.md` listed three update tools with overlapping scope (KG-31).
  `.github/dependabot.yml` already covers GitHub Actions. A search for `author:app/renovate` finds no
  pull requests, so Renovate probably never ran.
- Fix: one owner per scope. `updates.yml` owns `flake.lock`. Dependabot owns GitHub Actions versions.

## Changes

- Deleted `renovate.json`.
- Removed Renovate from `ARCHITECTURE.md`, `TESTING-AND-CI.md` and `UPDATES.md`.
- Marked KG-31 resolved in `KNOWN-GAPS.md` (kept so links still work), removed its row and renumbered the
  ranks, and dropped the two Renovate open questions.
- The earlier [flake update automation review](2026-12-04-flake-update-automation.md) is a dated record
  and is unchanged.

## Owner action

If the Renovate app is installed on the account, uninstall it at
https://github.com/settings/installations. Without `renovate.json` the app would open an onboarding pull
request instead of doing nothing.

## Validation

- `rg -i renovate` finds only the resolved KG-31 entry, the note in `UPDATES.md` and the dated reviews.
- No workflow, script or Nix file referenced `renovate.json`.
- `scripts/check-action-pins.py` passes. `check-security-invariants.py` needs `nix`, which was not
  available here, so CI is the check.
- Documentation and one deleted config only. No Nix change, no host affected.

## Rollback

Revert the squash commit. Do not re-add the file while `updates.yml` is active.
