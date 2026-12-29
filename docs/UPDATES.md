# Updates

Where dependency updates come from and how to review them. For how a merged update reaches hosts, see [Deployment](DEPLOYMENT.md#two-delivery-paths).

## Principle

Updates arrive as pull requests. Merging one deploys it to all five hosts the next night, with no staged rollout. Review before you merge.

## Update sources

| Source | Updates | When | Merges itself |
|---|---|---|---|
| `updates.yml` | `flake.lock` | Mondays 09:00 UTC, or by hand | Yes, by squash |
| Dependabot | GitHub Actions versions | Weekly | No |
| Renovate | Container images pinned by digest | Mondays before 06:00 Toronto time | No |

The three do not overlap. Setup and repair of the first one are in [Flake update automation](FLAKE-UPDATE-AUTOMATION.md).

The weekly lock update asks GitHub to merge it automatically. While the `Protect main` ruleset is disabled, no check is required before that merge ([KG-26](KNOWN-GAPS.md#kg-26-github-compromise-equals-fleet-root)).

## Review a lock file update

On the update branch:

```bash
git diff --stat origin/main -- flake.lock
nix flake check --no-build --show-trace
just diff <host>        # on that host: what would change
```

- Look hardest at `nixpkgs`, `sops-nix`, `home-manager`, `nix-cachyos-kernel` and `hyprland`.
- Pull request CI evaluates hosts but does not build them. To build all five, run `ci.yml` by hand on the branch.
- A lock change that brings in a known vulnerability can fail the OSV scan ([Testing and CI](TESTING-AND-CI.md#github-workflows)).

## Update by hand

```bash
just update-pr <input>      # one input, on a new branch, with a pull request
```

Leave out the input to update everything. For risky changes, update one input at a time so a problem has one cause.

## Container images

LiveKit and lk-jwt-service are pinned by tag and digest in `modules/features/matrix-rtc.nix` and `image-security.yml`. Renovate updates both files together. Read the release notes before merging: lk-jwt-service 0.11.0, for example, dropped standalone mode. Images not pinned by digest are not tracked ([KG-25](KNOWN-GAPS.md#kg-25-mutable-container-image-tags)).

## When an upgrade fails

A failed nightly upgrade raises `SystemdUnitFailed`. Read `journalctl -u nixos-upgrade.service`, then [roll back](DEPLOYMENT.md#roll-back) if the host is unhealthy.
