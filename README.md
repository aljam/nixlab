# Nixlab

[![CI](https://github.com/Aljam/nixlab/actions/workflows/ci.yml/badge.svg)](https://github.com/Aljam/nixlab/actions/workflows/ci.yml)
[![Security](https://github.com/Aljam/nixlab/actions/workflows/security.yml/badge.svg)](https://github.com/Aljam/nixlab/actions/workflows/security.yml)
[![License](https://img.shields.io/github/license/Aljam/nixlab?label=license)](LICENSE.md)
[![Flake](https://img.shields.io/badge/Nix-Flake-5277C3?logo=nixos&logoColor=white)](flake.nix)
[![SOPS](https://img.shields.io/badge/secrets-SOPS%20%2B%20age-2F855A?logo=gnuprivacyguard&logoColor=white)](https://github.com/getsops/sops)
[![Home Manager](https://img.shields.io/badge/Home-Manager-7EBB4B?logo=nixos&logoColor=white)](https://github.com/nix-community/home-manager)

Nixlab is a single Nix flake that defines five NixOS machines: two desktops and three rack servers. It also defines the secrets policy, monitoring, tests and CI that keep them consistent. The repository is the source of truth for the fleet. `main` is the production branch.

> **Read this before merging to `main`.** Every host runs `system.autoUpgrade` against `github:Aljam/nixlab/main` daily at 04:00 (30 minute random delay, no automatic reboot). There is no release branch and no CI gate in front of the nightly pull, so a merge to `main` reaches the whole fleet within about a day even if nobody runs the `deploy` app or CI fails. See [Deployment](docs/DEPLOYMENT.md#two-delivery-paths).

## Hosts

| Host | Role | Entry point |
|---|---|---|
| `navi` | Desktop workstation (AMD GPU, Hyprland, gaming) | [`docs/hosts/navi.md`](docs/hosts/navi.md) |
| `oryx` | System76 laptop (NVIDIA PRIME, Hyprland, gaming) | [`docs/hosts/oryx.md`](docs/hosts/oryx.md) |
| `r820` | PostgreSQL and libvirt server | [`docs/hosts/r820.md`](docs/hosts/r820.md) |
| `r730` | ZFS and GPU inference server (Inkling on two Tesla P40s) | [`docs/hosts/r730.md`](docs/hosts/r730.md) |
| `r730xd` | Media, applications, monitoring and backup server | [`docs/hosts/r730xd.md`](docs/hosts/r730xd.md) |

Public traffic reaches the servers only through an HAProxy instance on the pfSense gateway, which is outside this repository. See [Networking](docs/NETWORKING.md).

## Quick start

```bash
git clone https://github.com/Aljam/nixlab.git && cd nixlab
nix flake show                                   # list hosts, checks, apps
nix fmt -- --ci                                  # formatting gate
nix flake check --no-build                       # evaluate everything, build nothing
nix build .#nixosConfigurations.r730xd.config.system.build.toplevel --no-link
```

The full walkthrough, including prerequisites and the heavier checks, is in [Getting started](docs/GETTING-STARTED.md).

## Deploying

```bash
nix run .#deploy-plan -- r820     # read-only: runs the guards and prints the plan
nix run .#deploy -- r820          # switches the host to the current origin/main revision
```

`deploy` refuses to run from a dirty tree, requires a full 40-character commit that equals `origin/main`, and runs `nix flake check` first. It only targets `r820`, `r730` and `r730xd`. Desktops are rebuilt locally. Details and caveats are in [Deployment](docs/DEPLOYMENT.md).

## Documentation map

The index with every page is [`docs/README.md`](docs/README.md). The pages most readers need first:

| Need | Page |
|---|---|
| Set up a checkout and build things | [Getting started](docs/GETTING-STARTED.md) |
| Understand the layout and trust boundaries | [Architecture](docs/ARCHITECTURE.md) |
| Flake inputs, outputs, adding hosts, modules, users, secrets | [Flake](docs/FLAKE.md) |
| What each host does and exposes | [Hosts](docs/HOSTS.md) |
| Every custom module and its options | [Modules](docs/MODULES.md) |
| SOPS, rotation and incident response | [Secrets](docs/SECRETS.md) |
| Ports, firewall, proxy, VPN, DNS, TLS | [Networking](docs/NETWORKING.md) and [Security](docs/SECURITY.md) |
| Tests and CI gates | [Testing and CI](docs/TESTING-AND-CI.md) |
| Cachix and binary caches | [Cachix](CACHIX.md) |
| Something is broken | [Troubleshooting](docs/TROUBLESHOOTING.md) |
| Contributing a change | [Contributing](docs/CONTRIBUTING.md) |
| Known defects and open questions | [Known gaps](docs/KNOWN-GAPS.md) |
| What the open pull requests change | [Pending changes](docs/PENDING-CHANGES.md) |

## Ground rules

- Never commit plaintext secrets. Secrets live in `secrets/*.yaml` encrypted with SOPS and age. See [Secrets](docs/SECRETS.md).
- Agent and automation rules are in [`AGENTS.md`](AGENTS.md). They forbid reading `secrets/**` and `.sops.yaml` and running deploy commands.
- These docs were written from static analysis of the repository at `main` commit `abb49ec`. Nothing here was verified against live hosts. Statements that need a live check are marked as open questions.
