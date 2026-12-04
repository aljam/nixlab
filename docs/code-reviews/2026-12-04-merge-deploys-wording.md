# Code review: "merging does not deploy" wording (2026-12-04)

Revision reviewed: `ccc879c` (`main`, "chore: update flake.lock (#951)").

Review order follows `AGENTS.md`: security first, then KISS, then DRY. One concern: the update
automation said merging does not deploy, which is false.

## Summary

| ID | Severity | Type | Title | Status |
| --- | --- | --- | --- | --- |
| F1 | MEDIUM | Misleading documentation | `updates.yml` and its docs say merging does not deploy | Fixed in this PR |

## F1. MEDIUM: Merging does deploy

- Evidence: `modules/features/automatic-updates.nix` sets `system.autoUpgrade` against `github:Aljam/nixlab`
  at 04:00 on every host, with no reboot. `README.md`, `docs/UPDATES.md` and `docs/DEPLOYMENT.md` already say
  a merge to `main` reaches the fleet within about a day. `updates.yml` (header comment and generated pull
  request body) and `docs/FLAKE-UPDATE-AUTOMATION.md` said "Merging does not deploy; hosts are deployed
  manually."
- Impact: the reader of an auto-merging pull request believes there is a manual gate between merge and
  hosts. There is none. The only gates are `Evaluate Nix checks` before the merge and a failing build on
  the host, which leaves it on its current generation.
- Fix: say so in the workflow comment, the generated pull request body and the automation doc. Also
  correct the rollback and residual-risk notes in the same doc. No behaviour changes.

## Not changed

- The dated review [`2026-12-04-flake-update-automation.md`](2026-12-04-flake-update-automation.md)
  contains the same claim (F6 and Decisions). It is a record of what was written then and is left as is.

## Validation

- `rg -i "does not deploy"` finds only the dated reviews (this one and the earlier one).
- `scripts/check-action-pins.py` passes. No Nix file changed and no host is affected.

## Rollback

Revert the squash commit.
