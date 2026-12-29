# Cachix and binary caches

How the fleet uses binary caches, what CI pushes and when, and how to diagnose cache misses. The cache list and its rules are also summarised in [`docs/nix-cache.md`](docs/nix-cache.md). The hygiene report is in [`docs/cachix-hygiene.md`](docs/cachix-hygiene.md).

Statements about the Cachix service itself (storage limits, retention, who holds the signing key) are not visible from the repository and are marked as open questions.

## Contents

- [Cache inventory](#cache-inventory)
- [How hosts use the caches](#how-hosts-use-the-caches)
- [What CI pushes](#what-ci-pushes)
- [Credentials](#credentials)
- [Use the cache from a non-fleet machine](#use-the-cache-from-a-non-fleet-machine)
- [Push a closure by hand](#push-a-closure-by-hand)
- [Avoid unnecessary rebuilds](#avoid-unnecessary-rebuilds)
- [Cache misses](#cache-misses)
- [Desktop kernel cache](#desktop-kernel-cache)
- [Troubleshooting](#troubleshooting)
- [Observations](#observations)

## Cache inventory

All substituters and trusted public keys live in one file, `modules/features/nix-cache.nix`. Hosts get them through `modules/roles/common.nix`.

| Cache | URL | Purpose | Written by |
|---|---|---|---|
| `cache.nixos.org` | `https://cache.nixos.org` | Official NixOS cache | NixOS infrastructure |
| `aljam` | `https://aljam.cachix.org` | Complete NixOS system closures for this fleet | This repository's CI |
| `nix-community` | `https://nix-community.cachix.org` | Community builds | nix-community |
| `nix-gaming` | `https://nix-gaming.cachix.org` | Gaming dependencies | nix-gaming |
| `hyprland` | `https://hyprland.cachix.org` | Hyprland dependencies | Hyprland |
| `lantian` | `https://cache.lantian.pub/lantian` | CachyOS kernel builds | nix-cachyos-kernel maintainer |

The module asserts that URLs are unique, keys are unique and every URL uses HTTPS. The public keys are intentionally public. Read them from `modules/features/nix-cache.nix` rather than copying them into other documents. The policy for adding and removing caches is in [`docs/nix-cache.md`](docs/nix-cache.md).

## How hosts use the caches

- Every host sets `nix.settings.substituters` and `nix.settings.trusted-public-keys` from `nix-cache.nix`. No host-specific cache configuration exists.
- Nix tries substituters in order and builds locally when none has the path or when the signature does not match a trusted key.
- `nix.settings.trusted-users` is not set by the repository, so only `root` may add substituters at the command line. Commands below that pass `--option` therefore need `sudo` or a user that your Nix configuration trusts.
- The repository sets no `nixConfig` in `flake.nix`, so a fresh checkout on a non-fleet machine does not inherit these caches ([Use the cache from a non-fleet machine](#use-the-cache-from-a-non-fleet-machine)).

## What CI pushes

Only the `aljam` cache is written by CI. The token comes from the GitHub secret `CACHIX_AUTH_TOKEN`.

| Workflow | Trigger | Cachix role | Notes |
|---|---|---|---|
| `ci.yml` | Pull request | Read-only. `authToken` is empty for `pull_request` | PR jobs evaluate only. `build-hosts` does not run on PRs ([Testing and CI](docs/TESTING-AND-CI.md#github-workflows)) |
| `ci.yml` | Push to `main`, manual run | Push | `build-hosts` builds `nixosConfigurations.<host>.config.system.build.toplevel` for all five hosts (`navi`, `oryx`, `r820`, `r730`, `r730xd`) and pushes the full closure with `nix path-info --recursive "$BUILD_PATH" \| cachix push aljam` |
| `cache-warm.yml` | Manual only | Push | Same build and push for all five hosts. Use before a fleet rollout or after a large `flake.lock` update |
| `vm-tests.yml` | Nightly 04:00 UTC, manual | Authenticated | Builds `monitoring-health`, `firewall-isolation`, `admin-isolation` |
| `cachix-hygiene.yml` | Manual only | Read only (`cachix use`) | Report only; an earlier defect that ran `nix store gc` is fixed ([KG-02](docs/KNOWN-GAPS.md#kg-02-cachix-hygienesh-runs-nix-store-gc)); see [`docs/cachix-hygiene.md`](docs/cachix-hygiene.md) |
| `security.yml` job `nix` | PR, push, weekly | None | Uses the Determinate installer without Cachix, so `nix flake check` there builds every check from the public caches only |

Policy statement in the previous version of this page: only complete system closures are pushed, never check results or development shells. The workflows implement that for the explicit `cachix push` steps. They also use `cachix/cachix-action` with `useDaemon: false` and no `skipPush`, and the action's documented behaviour in that mode is to push paths added to the store during the job when a token is present. Open question: confirm from a job log whether `nix flake check` outputs and VM-test closures also reach `aljam` on push and nightly runs. If they do, the closure-only policy is not what the cache contains.

`extraPullNames: nix-community,nix-gaming,hyprland` makes CI read from the same three third-party caches that hosts trust.

## Credentials

| Item | Where | Notes |
|---|---|---|
| `CACHIX_AUTH_TOKEN` | GitHub Actions secret | Needs push permission for the `aljam` cache. Never printed by the workflows |
| Cache signing key | Not in the repository | Hosts trust the `aljam` public key in `nix-cache.nix`. Whether Cachix or the owner holds the private key is not visible. Open question |
| Personal tokens | `cachix authtoken` on an operator machine | Stored in the operator's `~/.config/cachix`. Do not paste into issues or logs |

Rotation:

1. Create a new token in the Cachix dashboard with push access to `aljam`.
2. Replace the GitHub secret `CACHIX_AUTH_TOKEN`.
3. Re-run `Cache warm` and confirm the push succeeds.
4. Revoke the old token in Cachix.

Rotating the signing key is a fleet-wide change. Hosts reject paths signed by an unknown key, so the new public key must be added to `nix-cache.nix` and deployed before the old key is retired. A host that cannot substitute will build locally, which on the servers is slow.

## Use the cache from a non-fleet machine

Read-only use needs no token.

```bash
# One-off, trusted user or root
nix build \
  --option extra-substituters 'https://aljam.cachix.org' \
  --option extra-trusted-public-keys '<aljam public key from modules/features/nix-cache.nix>' \
  .#nixosConfigurations.r820.config.system.build.toplevel

# Persistent, with the Cachix CLI
cachix use aljam
```

Pushing needs a token with write access and is not required for normal development. Use the [explicit push](#push-a-closure-by-hand) only for a deliberate cache seed.

## Push a closure by hand

Build and push a single host's system closure. The path is the only thing pushed.

```bash
host=r820
nix build ".#nixosConfigurations.${host}.config.system.build.toplevel" \
  --no-link --print-out-paths > result-path
cachix push aljam < result-path
```

This runs `cachix push`, which uploads to a shared cache, so do it only from a revision that is on `main`. Avoid pushing development shells, package collections or results built from a dirty tree.

## Avoid unnecessary rebuilds

What already limits work:

- PR CI evaluates and does not build hosts, and the `changes` job skips `nix-check` when no Nix-related path changed.
- `concurrency` groups cancel superseded runs of `ci.yml` (all events) and `security.yml` (pull requests only).
- `cache-warm.yml` and `vm-tests.yml` do not cancel in-progress runs of the same group.
- Hosts download closures from `aljam` when `main` CI has already built them.

What you can do:

- Run `Cache warm` after a `flake.lock` merge and before deploying, so the servers substitute rather than compile.
- Keep PRs from touching `flake.lock` unless intended. A lock change invalidates almost every store path.
- Avoid evaluating with a different `nixpkgs` than the lock: do not use `--override-input` for work you intend to deploy.
- Build locally with the same flake revision that CI builds. A dirty tree changes `system.configurationRevision` and can change derivations that embed it.
- Do not add new substituters in host modules ([`docs/nix-cache.md`](docs/nix-cache.md)).

## Cache misses

Symptoms: a host compiles a package that CI already built, `nixos-upgrade.service` runs for a long time, or a build downloads nothing from `aljam`.

Read-only diagnostics:

```bash
# Which substituters and keys does this machine use?
nix config show | grep -E '^(substituters|trusted-public-keys|extra-)'

# Would this build be served from a cache? Lists what would be built and what would be fetched.
nix build --dry-run ".#nixosConfigurations.r820.config.system.build.toplevel"

# Is a specific store path in the aljam cache?
nix path-info --store https://aljam.cachix.org /nix/store/<hash>-<name>

# Cache metadata
curl -sS https://aljam.cachix.org/nix-cache-info
```

| Cause | Check | Remedy |
|---|---|---|
| `main` CI has not finished or failed | Actions run for the commit | Wait, or run `Cache warm` |
| The closure was never pushed (PR build, dirty tree, local commit) | `nix path-info --store https://aljam.cachix.org` on the toplevel | Merge, or [push by hand](#push-a-closure-by-hand) from `main` |
| `flake.lock` or inputs differ from the build | `git rev-parse HEAD`, `git status` | Build from the same revision |
| Signature or key mismatch | `nix build` output mentions an untrusted or missing signature | Compare `trusted-public-keys` with `nix-cache.nix` |
| Negative cache | Nix cached a "not found" for a few minutes | Retry after a short wait |
| Substituter unreachable | `curl -sS https://aljam.cachix.org/nix-cache-info` | Check DNS and the gateway ([Troubleshooting](docs/TROUBLESHOOTING.md#cachix-and-cache-issues)) |
| Source-only dependency (unfree, custom overlay, kernel) | `nix build --dry-run` lists a derivation to build | See [Desktop kernel cache](#desktop-kernel-cache) |

## Desktop kernel cache

`modules/roles/desktop-node.nix` sets `boot.kernelPackages` to the CachyOS kernel from the `nix-cachyos-kernel` input, which `navi` and `oryx` use. The previous version of this page described using the [CachyOS kernel maintainer's binary cache](https://github.com/xddxdd/nix-cachyos-kernel/issues/110) because a first rebuild otherwise compiled the kernel and could run out of space. `modules/features/nix-cache.nix` on `main` does not list that cache, so a desktop does not use it unless you pass it on the command line. Open question: whether a normal rebuild finds the kernel in `aljam` or `cache.nixos.org` ([KG-37](docs/KNOWN-GAPS.md#kg-37-desktop-kernel-cache-is-not-configured)).

If a desktop build compiles the kernel and fails on space, build without activating and pass the cache explicitly. The key is the maintainer's published public key, copied from the existing instruction:

```bash
sudo nixos-rebuild build --flake ".#$(hostname -s)" \
  --option extra-substituters https://cache.lantian.pub/lantian \
  --option extra-trusted-public-keys 'lantian:WVGO7vsRMSEN+h7Lp7kv6SAmrkEXgUGbbXm7jMDjBuQ='
```

Rerun with `switch` in place of `build` to apply. Confirm the URL and key against the maintainer's current documentation before use, since this repository does not pin them. If the kernel still compiles, check free space and inodes on the Nix store filesystem and on the daemon's build filesystem. `/build` in the error is the sandbox path, not necessarily a mount.

## Troubleshooting

| Symptom | Likely cause | Check and fix |
|---|---|---|
| `cachix push` fails with 401 or 403 in CI | Token missing, expired, or lacking push permission | Confirm `CACHIX_AUTH_TOKEN` exists and has push access to `aljam`. Rotate as above |
| Push step skipped on a PR | By design: `authToken` is empty for `pull_request` | None |
| Hosts compile what CI built | Cache miss | [Cache misses](#cache-misses) |
| `build-hosts` fails for one host | Host evaluation or build error | Run `nix build .#nixosConfigurations.<host>.config.system.build.toplevel` locally and read the trace ([Troubleshooting](docs/TROUBLESHOOTING.md#build-failures)) |
| Cache keeps growing | Extra paths pushed by the action's post step, or many closures | Inspect workflow logs for pushes. Retention and size limits are Cachix settings outside the repository |
| `scripts/cachix-hygiene.sh` deleted store paths on the runner | A backtick in an `echo` string runs `nix store gc` as a command substitution | Fixed by [#990](https://github.com/aljam/nixlab/pull/990), [KG-02](docs/KNOWN-GAPS.md#kg-02-cachix-hygienesh-runs-nix-store-gc) |

## Observations

| Observation | Reference |
|---|---|
| The earlier page named the cache `nixlab`, said pushes build only `navi`, and asked for a `host` input. The workflows use `aljam`, build all five hosts on push to `main`, and have no `host` input | Corrected here |
| `cachix-hygiene.sh` ran `nix store gc` through a backtick in its report text (fixed) | [KG-02](docs/KNOWN-GAPS.md#kg-02-cachix-hygienesh-runs-nix-store-gc) |
| The `security.yml` flake check is not backed by Cachix | [Testing and CI](docs/TESTING-AND-CI.md#github-workflows) |
| Host lists in `ci.yml`, `cache-warm.yml` and `cachix-hygiene.yml` are hard-coded | [KG-28](docs/KNOWN-GAPS.md#kg-28-hard-coded-host-lists) |
| Cache size, retention and signing-key custody are not documented | Open question |
