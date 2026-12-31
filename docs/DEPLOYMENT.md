# Deployment

How a change on `main` reaches a host, how to check it, and how to undo it.

- [Everyday commands](#everyday-commands)
- [Two delivery paths](#two-delivery-paths)
- [Prerequisites](#prerequisites)
- [Plan](#plan)
- [Deploy](#deploy)
- [Manual rebuild on the host](#manual-rebuild-on-the-host)
- [Verify](#verify)
- [Roll back](#roll-back)
- [Check what is running](#check-what-is-running)
- [Known defects](#known-defects)

## Everyday commands

Run `just` for the list. `[host]` defaults to the machine you are on.

| Task | Command |
|---|---|
| Rebuild now, or at next boot | `just switch`, `just boot` |
| Try it until the next reboot | `just test` |
| Show what would restart | `just dry` |
| Build, or compare with the running system | `just build [host]`, `just diff [host]` |
| Update inputs, or do it in a pull request | `just update [input]`, `just update-pr [input]` |
| Undo, or list generations | `just rollback`, `just generations` |
| Clean up old generations | `just gc` |
| Check or format the flake | `just check`, `just fmt` |
| Preview or run a server deploy | `just deploy-plan [host]`, `just deploy [host]` |

In fish, `nrs` is short for `just switch`. The other daily recipes have the same kind of abbreviation, listed in `users/aljam/modules/core/shell.nix`.

## Two delivery paths

| Path | When | Hosts |
|---|---|---|
| Nightly pull | 04:00 plus up to 30 minutes | All five |
| `nix run .#deploy` | When you run it | `r820`, `r730`, `r730xd` |

Both switch to the tip of `main`. That means:

- A merge reaches every host within a day, even if CI failed. If the build fails on a host, that host stays on its current version.
- Hosts never reboot by themselves. A new kernel waits for you to reboot.
- A rollback on one host lasts only until the next night, unless `main` changes too.

## Prerequisites

- A clean checkout with `HEAD` at the tip of `origin/main`.
- The deploy key at `~/.ssh/nixlab_deploy`, or its path in `NIXLAB_DEPLOY_KEY`.
- Each server's host key already in `known_hosts`. Unknown or changed keys are refused.
- Time. Both apps run the full `nix flake check` first, including VM tests.

What the deploy key can and cannot do is in [Security](SECURITY.md#deployment-access).

## Plan

```bash
nix run .#deploy-plan               # all three servers
nix run .#deploy-plan -- r820       # one server
```

This runs the same guards and prints the revision and hosts. It connects to nothing.

## Deploy

This changes running systems. Services whose units changed will restart.

```bash
nix run .#deploy -- r820            # one server
nix run .#deploy -- r730 r730xd     # several, in this order
nix run .#deploy                    # r820, r730, then r730xd
```

Pass host names only; the revision is always `HEAD`. Each server checks for itself that the revision is the tip of `main` before it rebuilds. The run stops at the first failure, and servers already switched stay switched.

Suggested order, checking each before the next:

1. `r730`: only inference depends on it.
2. `r820`: a restart interrupts databases and sign-in.
3. `r730xd`: last, because it monitors the others.

## Manual rebuild on the host

Use this for desktops, or for a server you cannot deploy to. Run it as a `wheel` user; root SSH is off.

```bash
sudo nixos-rebuild switch --flake .#navi                         # from a checkout
sudo nixos-rebuild switch --flake github:Aljam/nixlab/main#r820  # from GitHub
```

`test` instead of `switch` activates the change but leaves the boot default alone.

## Verify

```bash
systemctl --failed                           # expect nothing new
nixos-version --configuration-revision       # the revision you deployed
journalctl -b -p warning --since '-15min'    # fresh warnings
```

| Host | Also check |
|---|---|
| `r820` | `systemctl status postgresql forgejo kanidm` |
| `r730` | `systemctl status nemochonk-inference`; `nvidia-smi` |
| `r730xd` | Grafana opens, alerts are quiet, public sites answer |

If something fails, go to [Troubleshooting](TROUBLESHOOTING.md#nixos-activation-failures).

## Roll back

```bash
sudo nixos-rebuild switch --rollback    # changes the running system
```

You can also pick an older generation in the boot menu. Then revert the commit on `main`, or the next nightly upgrade brings the problem back. Rolling back does not undo data changes such as database migrations; for those see [Backups](BACKUPS.md).

After a nightly upgrade, servers roll back by themselves when a critical service is down, and skip that revision until `main` moves. This does not cover manual deploys. See [Upgrade rollback](runbooks/upgrade-rollback.md).

## Check what is running

```bash
nixos-version --configuration-revision
nix store diff-closures /run/booted-system /run/current-system    # waiting for a reboot
```

## Known defects

- The deploy apps do not check host names, so a typo fails only after the full flake check ([KG-27](KNOWN-GAPS.md#kg-27-deploy-tooling-gaps)).
- The first installation of a new host is not documented ([Host onboarding](HOST-ONBOARDING.md#first-installation-not-documented)).
