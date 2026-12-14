# Deployment

How a change on `main` becomes the running configuration on a host, how to trigger it by hand, how to verify it, and how to undo it. The security boundary around the deploy credential is in [Security](SECURITY.md#deployment-access) and [`security/deploy-authorization.md`](security/deploy-authorization.md). Update cadence and lock-file handling are in [Updates](UPDATES.md).

State described: `main` at `abb49ec`. Pending changes are in [Pending changes](PENDING-CHANGES.md).

## Contents

- [Two delivery paths](#two-delivery-paths)
- [Prerequisites](#prerequisites)
- [Plan](#plan)
- [Deploy](#deploy)
- [Manual rebuild on the host](#manual-rebuild-on-the-host)
- [Deployment order](#deployment-order)
- [Verify](#verify)
- [Roll back](#roll-back)
- [Check what is running](#check-what-is-running)
- [New host bootstrap](#new-host-bootstrap)
- [Known defects](#known-defects)

## Two delivery paths

There are two independent ways a host moves to a new revision. Both end in `nixos-rebuild switch`, and they do not coordinate.

| Path | Trigger | Scope | Revision | Source |
|---|---|---|---|---|
| Nightly pull | `nixos-upgrade.timer` on every host at 04:00 plus up to 30 minutes | All five hosts, automatically | The tip of `main`, whether or not CI passed on it | `modules/features/automatic-updates.nix` |
| Operator push | `nix run .#deploy` from a trusted machine | `r820`, `r730`, `r730xd` by default, or the hosts you name | The commit that equals `HEAD` and the tip of `origin/main` | `flake.nix` apps `deploy`, `deploy-plan` |

Consequences you have to plan for:

- Merging to `main` is already a deployment: within about a day every host rebuilds from the merge commit, even if CI fails on it. The manual path only makes it happen sooner and in a controlled order.
- The nightly job never reboots (`allowReboot = false`) and the assertions forbid changing that. Kernel, initrd and some unit changes wait for the next manual reboot.
- Rolling a single host back does not stick: the next nightly run rebuilds from `main` again. Revert on `main` as well ([Roll back](#roll-back)).
- Desktops (`navi`, `oryx`) are not in the `deploy` host list. They get the nightly pull and are otherwise rebuilt locally with `nixos-rebuild`.

Operator push is revision-pinned, not branch-pinned. The deploy app sends a 40-character commit hash, and the host independently checks that the hash is the current tip of `refs/heads/main` on `https://github.com/Aljam/nixlab.git` before it rebuilds.

```mermaid
sequenceDiagram
    participant Op as Operator machine
    participant GH as GitHub (main)
    participant Host as Server (deploy user)
    Op->>Op: clean tree, HEAD equals origin/main
    Op->>Op: nix flake check
    Op->>Host: ssh deploy@host "deploy-rebuild switch REV"
    Host->>GH: git ls-remote refs/heads/main
    Host->>Host: REV must equal the tip
    Host->>GH: nixos-rebuild switch --flake git+URL?rev=REV#host
```

## Prerequisites

- A checkout of this repository with `main` fetched, a clean working tree, and `HEAD` equal to `origin/main`.
- Nix with flakes enabled on the operator machine ([Getting started](GETTING-STARTED.md)).
- The deploy private key. The app reads `~/.ssh/nixlab_deploy`, or the path in `NIXLAB_DEPLOY_KEY`. The matching public key is `secrets/deploy_authorized_key.pub`. Keep the private key out of the repository, off shared machines, and passphrase-protected.
- Name resolution and a known host key for each target. The app calls `ssh -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=10 deploy@<host>`. An unknown or changed host key fails the deploy, so connect once interactively as your normal user or add the key to `known_hosts` first. The repository does not provide an SSH config or hosts file. Open question: how the operator machine resolves `r820`, `r730` and `r730xd`.
- Enough time. Both apps run a full `nix flake check`, which builds every check including the NixOS VM tests ([Testing and CI](TESTING-AND-CI.md)).

## Plan

```bash
nix run .#deploy-plan                 # all deploy hosts
nix run .#deploy-plan -- r820         # one host
nix run .#deploy-plan -- r730 r730xd  # several hosts
```

`deploy-plan` refuses a dirty tree, resolves `HEAD`, requires it to equal `origin/main`, runs `nix flake check --show-trace`, and prints the revision and host list. It does not open an SSH connection and does not switch anything.

It does not validate the host names you pass. `nix run .#deploy-plan -- typo` prints `typo` and exits successfully. The failure only appears when `deploy` tries to connect ([KG-27](KNOWN-GAPS.md#kg-27-deploy-tooling-gaps)).

## Deploy

```bash
nix run .#deploy                      # r820, r730, r730xd in that order
nix run .#deploy -- r820              # one host
nix run .#deploy -- r730 r730xd       # several hosts, in the order given
```

What it does, for each host in order:

1. Runs the same preflight as `deploy-plan`.
2. Runs `ssh deploy@<host> "deploy-rebuild switch <rev>"`.
3. The host validates the revision against `main`, then runs `nixos-rebuild switch --flake git+https://github.com/Aljam/nixlab.git?rev=<rev>#<hostname>` as root through one sudo rule.

The script uses `set -euo pipefail`, so the first host that fails stops the run. Hosts that already switched stay switched. The host builds its own closure, using the Cachix substituters configured in `modules/features/nix-cache.nix` ([Cachix](../CACHIX.md)). A warm cache turns a deploy into a download plus activation. A cache miss makes the host compile locally, which on the servers can take a long time and use a lot of disk.

`switch` activates immediately. Services whose unit files changed restart. For `r820` that includes PostgreSQL if its unit or configuration changed, which interrupts the Matrix and PeerTube databases until it returns. Check the diff before deploying that host.

## Manual rebuild on the host

Use this for desktops, for a host you cannot reach as `deploy`, or when you need `boot` or `test` rather than `switch`. It runs as your own wheel user over SSH, or at the console. Direct root SSH login is disabled, so older instructions that use `--target-host root@<host>` do not work ([HOST-ONBOARDING](HOST-ONBOARDING.md)).

```bash
# On the host, as a wheel user. Builds from the GitHub revision, like the nightly job.
sudo nixos-rebuild switch --flake github:Aljam/nixlab#r820

# From a checkout on the host, to build local changes. Reports a dirty revision.
sudo nixos-rebuild switch --flake .#r820

# Build without activating, to see what would change.
nixos-rebuild build --flake .#r820
nix store diff-closures /run/current-system ./result
```

`sudo nixos-rebuild test` activates without making the generation the boot default, so a reboot returns to the previous generation. A build from a dirty tree sets `system.configurationRevision` to the flake's `dirtyRev`, so the running revision no longer names a commit on `main`.

## Deployment order

The repository does not define an order beyond the list in `flake.nix` (`r820`, `r730`, `r730xd`). The following is a recommendation, not repository behaviour:

1. `r730`: inference only, least dependent. Inkling is the only service that desktops use from it.
2. `r820`: PostgreSQL for Matrix and PeerTube, plus its own backups.
3. `r730xd`: monitoring, media and every public service. Deploy it last and only after the previous steps are healthy, because Prometheus and Alertmanager live here and it is the only host that alerts about the others.

Deploy one host at a time and verify before moving on. Deploy to a desktop only when you can sit at it, because a bad desktop generation can lock you out of the machine you administer from.

## Verify

On the target host, or over SSH as a wheel user:

```bash
systemctl --failed                                  # nothing unexpected
systemctl list-timers 'nixos-upgrade*'              # the nightly timer is present
nixos-version --configuration-revision              # the revision you deployed
systemctl status prometheus-node-exporter.service   # metrics are still exported
journalctl -b -p warning --since '-15min'           # fresh warnings after activation
```

Host-specific checks and failure modes:

| Host | Check |
|---|---|
| `r820` | `systemctl status postgresql.service`; `sudo -u postgres psql -c 'select 1'`; [`hosts/r820.md`](hosts/r820.md#common-failure-modes) |
| `r730` | `systemctl status inkling-inference.service`; GPU visible with `nvidia-smi`; [`hosts/r730.md`](hosts/r730.md#common-failure-modes) |
| `r730xd` | Grafana and Prometheus reachable, alerts quiet, public endpoints answer; [`hosts/r730xd.md`](hosts/r730xd.md) |

For `r730xd`, also confirm that `/mnt/media` keeps its shared `media` group ownership for new files. Alert-driven checks: [Monitoring](MONITORING.md) and [Runbook](RUNBOOK.md). For anything that fails, go to [Troubleshooting](TROUBLESHOOTING.md#nixos-activation-failures).

## Roll back

Rolling back is local to the host and needs a wheel user:

```bash
sudo nixos-rebuild switch --rollback         # activate the previous generation now
sudo nix-env --list-generations -p /nix/var/nix/profiles/system   # read-only: list generations
```

At boot you can also pick an earlier generation from the boot menu.

Hosts that enable `modules.features.upgrade-rollback` (the servers) do this by themselves when a nightly upgrade leaves a critical service down, and then skip that revision until `main` moves. It never acts on a manual deploy. See [Upgrade rollback](runbooks/upgrade-rollback.md).

A rollback is temporary unless `main` changes too. The nightly job will rebuild the host from `main` and undo the rollback. To make a rollback stick, revert the offending commit through a pull request and let CI pass, or deploy the reverted revision. Do not stop `nixos-upgrade.timer` as a long-term measure: the assertions in `automatic-updates.nix` fail any build that disables auto-upgrade, and a manual `systemctl stop` is lost at the next activation.

Rolling back does not undo state changes. PostgreSQL schema changes, restored backups, and application data migrations stay. Use the restore runbooks for data ([Recovery](RECOVERY.md), [Backups](BACKUPS.md)).

## Check what is running

```bash
# On a host
nixos-version --configuration-revision
readlink /run/current-system
nix store diff-closures /run/booted-system /run/current-system   # pending reboot changes
```

Fleet view: the `NixOSRevisionDrift` alert compares the running revision to `modules.features.drift-monitoring.expectedRevision`. That option is empty on `r730xd`, so the alert cannot fire ([KG-20](KNOWN-GAPS.md#kg-20-alerts-that-cannot-fire)). A failed nightly upgrade is covered by `SystemdUnitFailed` on every host. The `deployment-freshness` VM test covers the freshness metrics, not the alert wiring on a live host.

## New host bootstrap

[`HOST-ONBOARDING.md`](HOST-ONBOARDING.md) lists the repository changes a new host needs: host directory, role imports, `networking.fleet` entry, `flake.nix` entry, SOPS recipient and `.sops.yaml` rule, CI host lists. The repository does not document the first installation (partitioning, `disko`, first `nixos-install`) or how the host's age key is obtained before the first deploy. Open question, see [Secrets](SECRETS.md#add-a-host-recipient) for the recipient side.

## Known defects

The `deploy-status` app (broken: stray `fi`, and it called a command the forced-command user may not run) and the duplicated preflight were removed from `main` by merged [#926](https://github.com/aljam/nixlab/pull/926) and [#918](https://github.com/aljam/nixlab/pull/918). Both apps now share one `deployPreflight` in `flake.nix`. To compare a host's revision with `main`, use [Check what is running](#check-what-is-running).

| Defect | Effect | Reference |
|---|---|---|
| `deploy` and `deploy-plan` do not validate host arguments | A typo fails late, after a full flake check | [KG-27](KNOWN-GAPS.md#kg-27-deploy-tooling-gaps) |
| `flake.lock` lacks the `pulsemeeter` input | Fetching or evaluating from a clean lock can rewrite it or fail, and the FlakeHub publish job fails | [KG-01](KNOWN-GAPS.md#kg-01-flakelock-is-missing-the-pulsemeeter-pin) |
| Nightly pull and operator push both exist | Surprises during rollbacks | [Two delivery paths](#two-delivery-paths) |
