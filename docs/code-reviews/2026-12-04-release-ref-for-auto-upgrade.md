# Code review: hosts pull a CI-verified `release` branch (2026-12-04)

Revision reviewed: `ccc879c` (`main`, "chore: update flake.lock (#951)").

Review order follows `AGENTS.md`: security first, then KISS, then DRY. One concern: with auto-merging
lock updates, a merge to `main` reaches all five hosts the next night, but host builds only run after
the merge. Nothing connects a passing build to what the hosts pull.

## Summary

| ID | Severity | Type | Title | Status |
| --- | --- | --- | --- | --- |
| F1 | MEDIUM | Safety | Hosts pull `main`, so an unbuilt or failing commit is delivered fleet-wide | Fixed in this PR |
| F2 | LOW | Security | A new ref that hosts trust needs the same protection as `main` | Owner action |
| F3 | INFO | Rollback | Reverting this PR cannot promote itself | Documented |

## F1. MEDIUM: `main` is delivered before it is proven

- Evidence: `modules/features/automatic-updates.nix` pulls `github:Aljam/nixlab` at 04:00 on every host. The
  required check `Evaluate Nix checks` evaluates and does not build host closures. `ci.yml` `build-hosts`
  runs only on pushes to `main`, after the merge, and nothing waits for it.
- Impact: a commit that merges but fails to build is attempted on all five hosts. A failed build leaves a
  host on its current generation, but a commit that builds and misbehaves reaches every host at once.
- Fix: a `promote` job in `ci.yml` fast-forwards a `release` branch to a `main` commit only after
  `summary` passes. `select-hosts` selects all five hosts on every push, so a promoted commit has been built
  for every host. Hosts pull `github:Aljam/nixlab/release`.
- Why this shape: hosts get only built, cached closures (no compiling at 04:00), a red `main` leaves the
  fleet where it was, and the change is one job plus one line of Nix. The job uses the REST API, so it needs
  no checkout, writes no credential to disk and runs no third-party action. It only fast-forwards: a
  diverged `release` fails the job and is not overwritten.
- Limits: a successful build does not prove services start. This does not stage hosts or add a soak
  period. The operator path (`nix run .#deploy`) is unchanged and still takes the tip of `main`.

## F2. LOW: Protect the new ref

- Evidence: the ruleset `Protect main` covers `refs/heads/main` only.
- Impact: this is a single-maintainer repository, so the risk is an accidental force push or deletion of
  `release`, and a credential that can push to it (owner, flake bot App token, `promote`'s `GITHUB_TOKEN`)
  skipping CI. A deleted `release` makes every nightly pull fail until the next promote; hosts stay on
  their current generation.
- Action (optional, owner, needs admin): create the `Protect release` ruleset from
  [Updates](../UPDATES.md#how-a-merge-reaches-hosts). It blocks deletion and force pushes only, with no
  bypass actors. `promote` fast-forwards, which the ruleset allows.
- Residual risk: anyone with Contents write access can still fast-forward `release`. Closing that needs a
  required status check or a bypass-only identity. Both add moving parts (a required check on `release`
  races with the push that creates it; the Actions app is not accepted as a bypass actor on a personal
  repository). Not recommended for a single-maintainer homelab.

## F3. INFO: Rollback

- Reverting this PR removes the `promote` job from `ci.yml`, so the revert commit is never promoted and
  hosts that already follow `release` stay on it. After reverting, move `release` by hand
  (`git push origin <revert-sha>:release`; a fast-forward is allowed by the ruleset, a rewind needs the ruleset disabled first), or deploy the
  reverted revision with `nix run .#deploy`.

## Rollout

1. Merge. CI builds the merge commit on `main`; when it passes, `promote` creates `release`.
2. Optional: create the `Protect release` ruleset.
3. No manual host deploy is needed. The first nightly run still pulls `main` and activates the new
   configuration; later runs pull `release`. If `release` does not exist yet, the pull fails and the host
   stays on its generation.

## Validation

- `promote` script: stubbed `gh` run for the cases no `release`, ahead, identical, behind and diverged.
  Each took the expected branch.
- `scripts/check-action-pins.py` passes (the job uses no `uses:` step). `nix` was not available, so the
  one-line Nix change and the flake checks are left to CI.
- Documentation updated where it named the ref hosts pull: README, UPDATES, DEPLOYMENT, SECURITY,
  ARCHITECTURE, TESTING-AND-CI, MODULES, HOSTS, `hosts/navi.md` and KG-26's evidence.
