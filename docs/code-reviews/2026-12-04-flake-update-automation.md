# Code review: flake update automation (2026-12-04)

Revision reviewed: `0ee55aa` (`main`, "chore: update flake.lock (#916)").

Review order follows `AGENTS.md`: security first, then KISS, then DRY. One concern: make the
weekly `flake.lock` update pull request get created, checked and merged without manual steps.

## Scope and limits

- Read: `.github/workflows/{updates,ci,security}.yml`, `renovate.json`, `.github/dependabot.yml`,
  `docs/UPDATES.md`, `docs/audits/flake-lock-update-policy.md`, `scripts/check-action-pins.py`.
- Repository state was read through the GitHub API on 2026-12-04: repository merge settings, Actions
  permissions, the `Protect main` ruleset, and the logs of the last `Updates` runs.
- Not changed: `renovate.json`, rulesets and repository settings (need owner action), `flake.lock`.
- Validation: `actionlint` with `shellcheck`, `yamllint`, `scripts/check-action-pins.py`, and a local
  run of every `run:` script against a stub `gh` and a bare git remote. `nix` was not available and no Nix
  file changed. The workflow itself cannot run until the token is configured and the change is on `main`.

## Summary

| ID | Severity | Type | Title | Status |
| --- | --- | --- | --- | --- |
| F1 | HIGH | Broken automation | `Updates` has failed on every scheduled run since 2026-11-09 | Fixed in this PR |
| F2 | MEDIUM | Design | A `GITHUB_TOKEN` pull request would never get its required check | Fixed in this PR |
| F3 | LOW | Least privilege | Whole workflow had `contents: write` and `pull-requests: write` | Fixed in this PR |
| F4 | MEDIUM | Manual action | Repository setting "Allow auto-merge" is off | Manual action |
| F5 | INFO | KISS/DRY | Renovate `lockFileMaintenance` overlaps this workflow | Follow-up |
| F6 | INFO | Documentation | `docs/UPDATES.md` says pull-request CI builds `navi`; it does not | Follow-up |

## F1. HIGH: `Updates` fails on every scheduled run

- File: `.github/workflows/updates.yml`.
- Evidence: the 2026-11-09, 11-16, 11-23 and 11-30 runs end with
  `pull request create failed: GraphQL: GitHub Actions is not permitted to create or approve pull requests`.
  The Actions setting is off (`can_approve_pull_request_reviews: false`).
- Impact: the documented weekly update PR is never opened. Recent lock updates (#885, #916) came from a `chore/update-flake-lock` branch under the owner's account, not from this workflow.
- Fix: push and open the pull request with a GitHub App token, with a PAT as fallback. Do not turn the
  Actions setting on; that would let any workflow approve pull requests.

## F2. MEDIUM: `GITHUB_TOKEN` pull requests do not trigger checks

- Evidence: events created with `GITHUB_TOKEN` do not start workflow runs. `Protect main` requires
  `Evaluate Nix checks`, which comes from `security.yml` on `pull_request`.
- Impact: even with the setting on, the update PR would sit with no checks and could never auto-merge.
- Fix: the push and the pull request use the App or PAT token, so `Security` runs normally.

## F3. LOW: Over-broad default token

- Old workflow: `contents: write`, `pull-requests: write` for every step, `fetch-depth: 0`, and the
  checkout kept credentials on disk.
- Fix: workflow permissions are `contents: read`. The elevated token is created only after a change is
  detected, is limited to the repository and the two permissions needed, and is given to git through a
  credential helper reading `GH_TOKEN`, so it is neither written to disk nor passed on a command line.
  Checkout uses `persist-credentials: false`. The App token is revoked when the job ends.

## F4. MEDIUM: Auto-merge is not enabled for the repository

- Evidence: `allow_auto_merge: false`; also `delete_branch_on_merge: false`, `allow_update_branch: false`.
- Impact: `gh pr merge --auto` fails until the setting is on.
- Action: see [Flake update automation](../FLAKE-UPDATE-AUTOMATION.md). Not changed by this PR.

## F5. INFO: Two lock-file updaters

- `renovate.json` enables `lockFileMaintenance` with `automerge` on Monday before 04:00. A search for
  `author:app/renovate` finds no pull requests, so the Renovate app is probably not installed.
- If it is installed it will race this workflow and automerge the whole lock without the PR body listing.
- Follow-up (separate PR): remove the `lockFileMaintenance` block and the `nix` package rules, or retire this
  workflow. Do not run both.

## F6. INFO: Pull-request CI does not build hosts

- `docs/UPDATES.md` says pull-request CI builds `navi`. In `ci.yml`, `build-hosts` runs only for
  non-pull-request events, and the required check only evaluates and runs flake checks.
- Impact on this change: an auto-merged lock update is proven to evaluate, but host builds happen on
  `main` after the merge. Deployment stays manual, so wait for `CI` on `main` before deploying.
- Follow-up: correct the sentence in `docs/UPDATES.md`.

## Decisions

- One workflow, rewritten in place, not a second one. Branch name `chore/flake-update` and the Monday
  schedule are unchanged.
- `gh` for the pull request and auto-merge instead of `peter-evans/create-pull-request` and
  `peter-evans/enable-pull-request-automerge`. The latter runs the same `gh pr merge --auto`, so using `gh`
  removes two third-party actions that would hold a write token. Both are documented as drop-in options.
- `--squash`, because the ruleset requires linear history.
- `workflow_dispatch` input `auto_merge` lets a manual run skip auto-merge for a risky update.
- Auto-merge, not auto-deploy: `docs/UPDATES.md` still forbids unattended host upgrades.

## Rollout

1. Merge this PR (it changes no host).
2. Enable Allow auto-merge. Create the App (or PAT) and add the variable and secret.
3. Run `gh workflow run updates.yml -f auto_merge=false` and confirm the pull request and its checks.
4. Leave the Monday schedule to run with auto-merge.
