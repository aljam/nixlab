# Host onboarding

The repository changes needed to add or rebuild a host, in the order that avoids a broken build or a host that cannot decrypt its secrets. This is the authoritative procedure; [Flake architecture](FLAKE.md#add-a-host) links here.

What the repository does not contain is the first installation of an operating system on new hardware. See [First installation](#first-installation-not-documented).

## Contents

- [Repository changes](#repository-changes)
- [First installation (not documented)](#first-installation-not-documented)
- [First deployment](#first-deployment)
- [Verify](#verify)
- [Rebuild an existing host](#rebuild-an-existing-host)
- [Where host lists live](#where-host-lists-live)

## Repository changes

Work on a branch and open a PR ([Contributing](CONTRIBUTING.md)). None of these steps activates anything on a host.

| Step | File | Notes |
|---|---|---|
| 1 | `hosts/<name>/configuration.nix`, `hosts/<name>/hardware-configuration.nix` | Add `disko-config.nix` only if disko manages the disks. `r730` and `r730xd` do, `r820`, `navi` and `oryx` do not |
| 2 | `hosts/<name>/configuration.nix` | Import a role (`server-core`, `media-node`, `storage-node`, `desktop-node`) and the feature modules the host needs. Enable only what it needs ([Hosts](HOSTS.md#roles), [Modules](MODULES.md#enablement-patterns)) |
| 3 | `modules/features/networking-options.nix` | Add the host to `networking.fleet`. Each entry has a static `ip`. Desktops also carry `lanIp`, ZFS servers carry `zpool`. The module rejects duplicate addresses and addresses outside the allowed prefixes |
| 4 | `flake.nix` | Add the host to `hostConfigurations` through `mkHost { hostname = ...; extraModules = ...; }`. Add `diskoModule` to `extraModules` if disko is used. Add the name to `deployHosts` only if `nix run .#deploy` should target it |
| 5 | `.sops.yaml`, `modules/features/sops.nix`, `scripts/sops_policy.py` | Add the host's age recipient and its approved files in all three places, then re-encrypt with `sops updatekeys`. Procedure: [Add a host recipient](SECRETS.md#add-a-host-recipient) |
| 6 | `.github/workflows/ci.yml`, `cache-warm.yml`, `cachix-hygiene.yml` | Add the host to the hard-coded lists ([Where host lists live](#where-host-lists-live)). The eval job and `nix flake check` pick the host up automatically |
| 7 | `modules/features/prometheus-server.nix` and rules | Add scrape targets. A host that is not scraped is not monitored |
| 8 | `docs/hosts/<name>.md`, `docs/HOSTS.md` | Add the host page and inventory row ([Documentation conventions](CONTRIBUTING.md#documentation-conventions)) |

Validate before pushing with [Required validation](CONTRIBUTING.md#required-validation) and the [policy scripts](GETTING-STARTED.md#run-the-repository-policy-scripts). Build the new host's `toplevel`. A secret declared on a host that is not a recipient of its file fails the SOPS policy checks.

## First installation (not documented)

The repository has no installer script and no `nixos-anywhere` invocation. [Recovery media](RECOVERY.md#recovery-media) records the standard NixOS flow with the flake's installer image and `disko`, which `r730` and `r730xd` use through `disko-config.nix`. That flow has not been run end to end on these hosts, so the first-install procedure remains an open question tracked as [KG-27](KNOWN-GAPS.md#kg-27-deploy-tooling-gaps).

What the repository does show, and what follows from it:

- `sops-nix` derives the host's age identity from its SSH Ed25519 host key ([Replace or rebuild a host](SECRETS.md#replace-or-rebuild-a-host)). The key must therefore exist, and its age public key must be in `.sops.yaml`, before the first activation that needs a secret. Every host declares at least `aljam_password`, so a host that cannot decrypt `secrets/common.yaml` has no usable `aljam` login.
- SSH password and root login are disabled. A newly installed host is reachable only through a key that is already in its configuration ([User management](USER-MANAGEMENT.md#ssh-access)).
- The `deploy` user and its forced-command key are part of the configuration on every host ([Security](SECURITY.md#deployment-access)). They exist only after the first switch.

Open questions for the owner: how the first image is installed, where the host SSH key is generated, and how the recipient is added before the first boot.

## First deployment

| Host type | How |
|---|---|
| Desktop (`navi`, `oryx`) | On the machine: `sudo nixos-rebuild switch --flake .#<name>` from a checkout |
| Server already running a configuration from this flake | `nix run .#deploy -- <name>` once the host is in `deployHosts` and has the `deploy` user ([Deployment](DEPLOYMENT.md#deploy)) |
| Server that has no `deploy` user yet | Run `sudo nixos-rebuild switch --flake github:Aljam/nixlab#<name>` on the host as a wheel user ([Manual rebuild](DEPLOYMENT.md#manual-rebuild-on-the-host)) |

Direct root SSH is disabled (`PermitRootLogin = "no"`), so the earlier instruction `nixos-rebuild switch --flake .#r730xd --target-host root@r730xd` does not work and is removed. Use one of the paths above.

`switch` activates immediately. For a new host that is not a risk to existing services. For a rebuilt host, read [Deployment](DEPLOYMENT.md#deploy) first.

## Verify

Run the checks in [Deployment](DEPLOYMENT.md#verify), then per host:

- The host appears as `up` in Prometheus and in the dashboards ([Monitoring](MONITORING.md)).
- `systemctl --failed` is empty ([Runbook](RUNBOOK.md#system-services)).
- SOPS secrets are present: `sudo ls /run/secrets` lists names only. Do not print files.
- The firewall matches the intended exposure: `sudo nft list ruleset` on servers, `sudo iptables -S` on desktops ([Networking](NETWORKING.md#diagnostic-commands)).
- Backups and snapshots exist where applicable ([Backups](BACKUPS.md)).
- `nixos-version --configuration-revision` equals the commit on `main` ([Deployment](DEPLOYMENT.md#check-what-is-running)).

## Rebuild an existing host

- If the SSH host key is preserved, decryption keeps working.
- If it was regenerated, update the recipient and re-encrypt before deploying ([Replace or rebuild a host](SECRETS.md#replace-or-rebuild-a-host)).
- Data recovery is a separate task ([Backups](BACKUPS.md#restoring-data), [Recovery](RECOVERY.md)).

## Where host lists live

A new host must be added by hand to each of these ([KG-28](KNOWN-GAPS.md#kg-28-hard-coded-host-lists)):

| Place | What the list controls |
|---|---|
| `flake.nix` `hostConfigurations` | The host exists as a `nixosConfiguration` |
| `flake.nix` `deployHosts` | Targets of `nix run .#deploy` and `deploy-plan` |
| `modules/features/networking-options.nix` `fleet` | Address registry used by firewall, proxy and monitoring modules |
| `.sops.yaml`, `modules/features/sops.nix` `sopsApprovedFiles`, `scripts/sops_policy.py` | Who may decrypt which file ([KG-13](KNOWN-GAPS.md#kg-13-sops-policy-is-defined-in-three-places)) |
| `.github/workflows/ci.yml` (`all_hosts`, `host_paths`) | Which hosts CI builds |
| `.github/workflows/cache-warm.yml` (`matrix.host`) | Which hosts are warmed into Cachix |
| `.github/workflows/cachix-hygiene.yml` (`for host in`) | Which hosts the hygiene script protects |
