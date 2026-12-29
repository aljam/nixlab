# Nixlab

[![CI](https://github.com/Aljam/nixlab/actions/workflows/ci.yml/badge.svg)](https://github.com/Aljam/nixlab/actions/workflows/ci.yml)
[![Security](https://github.com/Aljam/nixlab/actions/workflows/security.yml/badge.svg)](https://github.com/Aljam/nixlab/actions/workflows/security.yml)
[![License](https://img.shields.io/github/license/Aljam/nixlab?label=license)](LICENSE.md)
[![Flake](https://img.shields.io/badge/Nix-Flake-5277C3?logo=nixos&logoColor=white)](flake.nix)
[![SOPS](https://img.shields.io/badge/secrets-SOPS%20%2B%20age-2F855A?logo=gnuprivacyguard&logoColor=white)](https://github.com/getsops/sops)
[![Home Manager](https://img.shields.io/badge/Home-Manager-7EBB4B?logo=nixos&logoColor=white)](https://github.com/nix-community/home-manager)

Nixlab is one Nix flake that defines five NixOS machines: two desktops and three rack servers. It also holds their secrets policy, monitoring, tests and CI.

> **Merging to `main` is a deployment.** Every host rebuilds from `main` each night at 04:00 (plus up to 30 minutes), whether or not CI passed. Hosts never reboot on their own. See [Deployment](docs/DEPLOYMENT.md#two-delivery-paths).

## Hosts

| Host | What it does |
|---|---|
| [`navi`](docs/hosts/navi.md) | AMD desktop: daily work, development and gaming |
| [`oryx`](docs/hosts/oryx.md) | System76 laptop with NVIDIA graphics |
| [`r820`](docs/hosts/r820.md) | PostgreSQL, Forgejo, Kanidm sign-in and the UPS |
| [`r730`](docs/hosts/r730.md) | Local AI model (NemoChonk) on two Tesla P40 GPUs |
| [`r730xd`](docs/hosts/r730xd.md) | Media, web apps, Matrix, monitoring and logs |

Public traffic arrives through HAProxy on the pfSense gateway, which is not configured in this repository. See [Networking](docs/NETWORKING.md).

## Quick start

You need Nix with flakes enabled, on `x86_64-linux`.

```bash
git clone https://github.com/Aljam/nixlab.git && cd nixlab
nix flake show                 # list hosts, checks and apps
nix fmt -- --ci                # check formatting
nix flake check --no-build     # evaluate everything, build nothing
```

Next step: [Getting started](docs/GETTING-STARTED.md).

## Everyday commands

| Task | Command |
|---|---|
| Rebuild the machine you are on | `just switch` |
| Preview a server deploy | `nix run .#deploy-plan -- r820` |
| Deploy a server | `nix run .#deploy -- r820` |
| Undo the last rebuild | `just rollback` |

`deploy` only works from a clean checkout at the tip of `origin/main`. The full command list is in [Deployment](docs/DEPLOYMENT.md#everyday-commands).

## Where to look

| I want to | Page |
|---|---|
| Understand the layout | [Architecture](docs/ARCHITECTURE.md) |
| Add a host, module, service, user or secret | [Flake](docs/FLAKE.md#how-to-add-things-safely) |
| Fix something broken | [Troubleshooting](docs/TROUBLESHOOTING.md) |
| Respond to an alert | [Runbooks](docs/runbooks/README.md) |
| Handle a secret | [Secrets](docs/SECRETS.md) |
| Contribute a change | [Contributing](docs/CONTRIBUTING.md) |
| See known problems | [Known gaps](docs/KNOWN-GAPS.md) |
| Find any other page | [Documentation index](docs/README.md) |

## Ground rules

- Never commit plaintext secrets. They live in `secrets/*.yaml`, encrypted with SOPS and age.
- Automated agents must follow [`AGENTS.md`](AGENTS.md).
- The docs describe the code on `main`. They cannot confirm what is running on a host, so check the host when it matters.
