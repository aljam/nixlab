# Updates

How dependencies and the lock file change, and how a merged change reaches the hosts. Delivery mechanics, verification and rollback are in [Deployment](DEPLOYMENT.md); this page covers the update inputs and the review of lock-file changes.

State described: `main` at `abb49ec`, from static reading. Changes proposed by open pull requests are marked and collected in [Pending changes](PENDING-CHANGES.md).

## Contents

- [Principle](#principle)
- [Update sources](#update-sources)
- [Weekly flake update workflow](#weekly-flake-update-workflow)
- [Renovate and Dependabot](#renovate-and-dependabot)
- [Review a lock-file update](#review-a-lock-file-update)
- [Manual update](#manual-update)
- [How a merge reaches hosts](#how-a-merge-reaches-hosts)
- [Rollback](#rollback)
- [Container images](#container-images)
- [Open questions](#open-questions)

## Principle

Updates are reviewed through pull requests. Merging to `main` is also a deployment: every host runs `system.autoUpgrade` against `github:Aljam/nixlab/release` every night ([Security](SECURITY.md#automatic-upgrades)). The earlier statement in this file that unattended upgrades must not be enabled was wrong. `modules/features/automatic-updates.nix` asserts that auto-upgrade is enabled and that `allowReboot` is false.

Consequences for update practice:

- A lock-file pull request that merges at 09:00 UTC reaches every host at about 04:00 the next night, provided CI passes on the merge commit. A commit whose CI run fails is not promoted and hosts stay on the previous `release`. Review before merging, not after.
- There is no staged rollout. All five hosts follow `main` on the same schedule.
- The kernel and some services need a manual reboot or restart after an upgrade because `allowReboot = false`.

## Update sources

| Source | Config | Schedule | Updates | Merges itself? |
|---|---|---|---|---|
| Flake update workflow | `.github/workflows/updates.yml` | Mondays 09:00 UTC, manual | Whole `flake.lock` (`nix flake update`) | Yes: squash auto-merge when the required check passes, once the owner has created its credentials ([setup](FLAKE-UPDATE-AUTOMATION.md)) |
| Renovate | `renovate.json` | Before 04:00 on Mondays | Lock-file maintenance, GitHub Actions digests | Lock maintenance: yes, `automerge` with `automergeType: pr` |
| Dependabot | `.github/dependabot.yml` | Weekly | GitHub Actions versions, commit prefix `ci` | No |
| Nightly host upgrade | `modules/features/automatic-updates.nix` | 04:00 plus up to 30 minutes, on each host | Applies `main` to the host. Does not change the lock file | Not applicable |

These three tools overlap and are not coordinated ([KG-31](KNOWN-GAPS.md#kg-31-update-automation-is-split-across-three-tools)). Whether the Renovate app is installed on the repository cannot be determined from the repository.

## Weekly flake update workflow

`updates.yml` (merged in [#932](https://github.com/aljam/nixlab/pull/932)) does the following:

1. Checks out `main`, installs Nix, runs `nix flake update` and keeps its output.
2. If `flake.lock` is unchanged, exits.
3. Creates a token. A GitHub App installation token (variable `FLAKE_BOT_CLIENT_ID`, secret `FLAKE_BOT_PRIVATE_KEY`, limited to Contents and Pull requests write) is preferred. The secret `FLAKE_UPDATE_PAT` is the fallback. If neither exists the job fails with the message `No token available`.
4. Creates the branch `chore/flake-update`, commits `chore: update flake.lock`, and force-pushes it. A branch of that name is overwritten each run.
5. Opens the pull request `chore: update flake.lock`, or edits the open one. The body lists the output of `nix flake update`, so each moved input is visible.
6. Runs `gh pr merge --auto --squash` on scheduled runs, and on manual runs unless the `auto_merge` input is unchecked. Squash is required because the ruleset on `main` requires linear history.

`GITHUB_TOKEN` is `contents: read` and is used only to authenticate Nix against the GitHub API. It is not used to push or open the pull request: GitHub does not start workflows for events created with `GITHUB_TOKEN`, so `Evaluate Nix checks` would never be reported and auto-merge would wait forever. Creating pull requests with `GITHUB_TOKEN` is also disabled for this repository, which is why the schedule failed before #932.

Before the first run the owner must turn on the repository setting Allow auto-merge (off when this page was written) and create the App or token. The checklist, token scopes and troubleshooting table are in [Flake update automation](FLAKE-UPDATE-AUTOMATION.md). Without Allow auto-merge the last step fails and the pull request stays open for a manual merge.

Auto-merge on a weekly lock update means unreviewed dependency changes reach all hosts the following night. The ruleset requires no reviews, so the `Evaluate Nix checks` status is the only gate ([Architecture](ARCHITECTURE.md#change-lifecycle), [KG-26](KNOWN-GAPS.md#kg-26-github-compromise-equals-fleet-root)). Treat the choice of required checks as a security decision. That check evaluates the flake and does not build every host closure.

## Renovate and Dependabot

`renovate.json`:

- Extends `config:recommended` and the dependency dashboard, schedule `before 4am on monday`, at most 2 pull requests per hour and 5 concurrent.
- `lockFileMaintenance` is enabled with `automerge: true` and `automergeType: "pr"`.
- `pinDigests: true`.
- Package rules group Nix flake inputs and GitHub Actions, and set `automerge: false` for `nixpkgs`, `nixpkgs-stable`, `nix-cachyos-kernel`, `hyprland` and `home-manager`.

Open question: the package rule that keeps higher-risk inputs manual applies to dependency updates, while `lockFileMaintenance` refreshes every locked input. Whether Renovate would still automerge a lock-file maintenance pull request that moves `nixpkgs` is not answered by the file. Verify in the Renovate dashboard before relying on the rule.

`.github/dependabot.yml` covers the `github-actions` ecosystem only, weekly. Actions are pinned to full commit SHAs (`scripts/check-action-pins.py` enforces this), so Dependabot and Renovate bump the SHA and the version comment together.

## Review a lock-file update

Do this for every lock-file pull request, from any source.

```bash
# What moved. Run on the update branch.
git diff --stat main -- flake.lock
nix flake metadata --json | jq -r '.locks.nodes | to_entries[] | select(.value.locked) | "\(.key) \(.value.locked.rev // .value.locked.narHash)"'

# Evaluate and check without building
nix flake check --no-build --show-trace

# Build the hosts the change affects, and report what would differ on the host
nix build -L .#nixosConfigurations.<host>.config.system.build.toplevel
nix store diff-closures /run/current-system ./result    # run on or against the matching host
```

Check in particular:

- `nixpkgs`, `sops-nix`, `home-manager`, `nix-cachyos-kernel`, `hyprland` and any service-specific input. A `sops-nix` change can alter how secrets are decrypted.
- That the lock file still contains every input declared in `flake.nix`. `main` is missing the `pulsemeeter` pin, which makes the FlakeHub publish step fail on `main` ([KG-01](KNOWN-GAPS.md#kg-01-flakelock-is-missing-the-pulsemeeter-pin)).
- That `ci.yml` and `security.yml` actually ran on the head commit. See [above](#weekly-flake-update-workflow).
- Pull requests only evaluate hosts. Build the hosts you care about locally, or run `ci.yml` manually on the branch (`workflow_dispatch`) to build all five hosts and populate [Cachix](../CACHIX.md).

The `vulnerability-scanning.yml` workflow runs OSV on lock-file changes with `fail-on-vuln: true`, so a lock update that introduces a known vulnerability can fail that job ([Testing and CI](TESTING-AND-CI.md#github-workflows)).

## Manual update

```bash
git switch -c chore/update-<input>
nix flake update <input>           # one input; omit the name to update all
git diff --stat flake.lock
nix flake check --no-build --show-trace
nix build -L .#nixosConfigurations.<host>.config.system.build.toplevel
```

Open a pull request and follow [Contributing](CONTRIBUTING.md#required-validation). Update a single input at a time when the change is risky, so a regression has one cause.

## How a merge reaches hosts

Two paths exist; both are described in [Deployment](DEPLOYMENT.md#two-delivery-paths).

| Path | When | Notes |
|---|---|---|
| Nightly `nixos-upgrade.service` | 04:00 plus up to 30 minutes, every host | Automatic, from the `release` branch. A build failure leaves the host on its current generation. Check `journalctl -u nixos-upgrade.service` |
| `nix run .#deploy -- <rev> <host>...` | On demand, from a checkout of `main`, for `r820`, `r730` and `r730xd` | Runs preflight, then asks the host to rebuild at that revision ([Deployment](DEPLOYMENT.md#deploy)) |

`release` is a branch that only the `promote` job in `ci.yml` moves. After a push to `main`, once `summary` passes (format, evaluation, and `build-hosts` for the affected hosts), the job fast-forwards `release` to that commit. Every push to `main` builds all five hosts, so a promoted commit has been built for every host. If CI fails or is cancelled, `release` stays where it was. Operator pushes (`nix run .#deploy`) still take the tip of `main`.

Optional: protect `release` against accidental deletion and force pushes. This is a single-maintainer repository, so the ruleset guards against mistakes, not against other contributors. It does not stop a compromised owner token or the flake bot App token from fast-forwarding `release`. Owner action, run once with admin rights. It needs no bypass actor, because `promote` only fast-forwards and fast-forwards are allowed. (The GitHub Actions app cannot be a bypass actor on a personal repository, so do not add one.)

```console
gh api repos/aljam/nixlab/rulesets -X POST --input - <<'JSON'
{
  "name": "Protect release",
  "target": "branch",
  "enforcement": "active",
  "conditions": { "ref_name": { "include": ["refs/heads/release"], "exclude": [] } },
  "bypass_actors": [],
  "rules": [{ "type": "deletion" }, { "type": "non_fast_forward" }]
}
JSON
```

After either path, check `systemctl --failed` and the host-specific health checks in [`hosts/`](HOSTS.md#roles). Deploy to a desktop only when you can sit at it.

## Rollback

If a generation causes a regression, roll back on the host:

```bash
sudo nixos-rebuild switch --rollback     # activates the previous system generation
```

This undoes the configuration, not state: database migrations, ZFS changes and files written by services remain. A rollback is also overwritten by the next nightly upgrade, which pulls `main` again. Revert or fix `main` first, or the problem returns the next night ([Deployment](DEPLOYMENT.md#roll-back)).

## Container images

Several services run container images with floating tags (for example `:latest`). They are not updated by the lock file, Renovate or Dependabot, and only `image-security.yml` scans three of them weekly ([KG-25](KNOWN-GAPS.md#kg-25-mutable-container-image-tags)).

## Open questions

- Is the Renovate app installed, and does its lock maintenance automerge `nixpkgs`?
- Which status checks does the `main` branch actually require, and is auto-merge enabled in repository settings?
- Is a failed nightly upgrade alerted? Drift detection exists, but `drift-monitoring.expectedRevision` is empty, so `NixOSRevisionDrift` cannot fire ([KG-20](KNOWN-GAPS.md#kg-20-alerts-that-cannot-fire)).
