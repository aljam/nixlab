# Architecture

How the repository is organised, how a host is put together, and where the trust boundaries are.

- [Overview](#overview)
- [Repository layout](#repository-layout)
- [How a host is composed](#how-a-host-is-composed)
- [Change lifecycle](#change-lifecycle)
- [Trust boundaries](#trust-boundaries)
- [Conventions](#conventions)

## Overview

One flake defines five hosts. pfSense, HAProxy, DNS, Tailscale admin and GitHub settings are configured elsewhere, so nothing here can describe them with certainty.

```mermaid
flowchart LR
  C[Public clients] -->|HTTPS| PF[pfSense: DNS, HAProxy, TLS]
  PF -->|allowed backend ports| R730XD["r730xd: apps, monitoring, logs"]
  PF -->|3000, 8443| R820["r820: PostgreSQL, Forgejo, Kanidm"]
  PF -->|8004| R730["r730: AI model"]
  R730XD -->|PostgreSQL over TLS| R820
  R730XD -.->|metrics| R820
  R730XD -.->|metrics| R730
  R730XD -.->|metrics over Tailscale| D["navi, oryx"]
  D -->|CIFS| NAS[(NAS)]
```

Every host also ships its journal to Loki on `r730xd`. Per-host detail is in [Hosts](HOSTS.md).

## Repository layout

| Path | Purpose |
|---|---|
| `flake.nix`, `flake.lock` | Inputs, `mkHost` and the host list; pinned versions |
| `hosts/<host>/` | What is specific to one machine. Keep it thin |
| `modules/roles/` | Bundles: `common`, `server-core`, `desktop-node`, `media-node`, `storage-node` |
| `modules/features/` | One concern per file, usually behind `modules.features.<name>.enable` |
| `modules/hardware/` | Dell fan control, and settings for the two desktops |
| `modules/installer/` | Recovery installer image |
| `users/aljam/` | Admin account and Home Manager configuration |
| `secrets/`, `.sops.yaml` | Encrypted secrets and who can decrypt them |
| `scripts/` | `apps.nix` (deploy apps), CI policy checks, helpers |
| `tests/` | `default.nix` registers the flake checks; the rest are the tests |
| `.github/`, `.forgejo/` | CI workflows |
| `justfile` | Shortcuts for everyday commands |

## How a host is composed

`mkHost` in `flake.nix` combines, in order:

1. `commonModules`: `roles/common.nix`, the deploy user, garbage collection, sops-nix and Home Manager.
2. `hosts/<host>/configuration.nix`, which imports a role and turns features on.
3. `users/aljam/nixos.nix`.
4. Extra modules: `desktopModules` for `navi` and `oryx`, System76 hardware support for `oryx`, disko for `r730` and `r730xd`.

It also records the Git revision in `system.configurationRevision`. What each layer provides is in [Hosts](HOSTS.md).

## Change lifecycle

```mermaid
flowchart LR
  A[Branch and PR] --> B[CI evaluates all hosts and runs the checks]
  B --> C[Merge to main]
  C --> D[CI builds hosts and fills the cache]
  C --> E[Hosts pull main at 04:00]
  C --> F[Optional: nix run .#deploy]
```

CI does not block a merge at the moment. The GitHub ruleset `Protect main` exists but is disabled, and the repository allows auto-merge (both read from GitHub on 2026-12-29). Anyone who can push to `main` controls root on every host within a day ([KG-26](KNOWN-GAPS.md#kg-26-github-compromise-equals-fleet-root)).

## Trust boundaries

| Boundary | Control |
|---|---|
| Internet to servers | HAProxy ends TLS. Servers accept backend ports from the gateway only, with the exceptions in [Networking](NETWORKING.md#direct-exposure-exceptions) |
| Public apps without their own sign-in | Kanidm forward auth on `r730xd` ([SSO runbook](runbooks/sso.md)) |
| LAN and Tailscale to hosts | SSH by key only, from `networking.sshAllowedSources` |
| Hosts to Loki | Fleet addresses only. The tenant header is not authentication ([KG-18](KNOWN-GAPS.md#kg-18-loki-is-unauthenticated-and-plaintext)) |
| `r730xd` to PostgreSQL | TLS and SCRAM, from one address |
| Operator to servers | A deploy key that can run one command, for the tip of `main` only |
| Secrets | Each file is encrypted to named hosts and decrypted at activation |

More: [Security](SECURITY.md) and [Networking](NETWORKING.md).

## Conventions

- Addresses and domains come from `modules/features/networking-options.nix`. Do not hard-code them.
- Services listen on `networking.servicesBindAddress` or loopback. An assertion rejects wildcard binds.
- To put a port behind HAProxy, add it to `networking.proxyBackendPorts`. Ports in `networking.internalOnlyPorts` can never be proxied.
- Declare secrets with `mkSecret`, which sets mode `0400`.
- Sandbox a service by adding it to `roles.security.systemdHardenedServices`.
- Custom metrics are `.prom` files in `/var/lib/node-exporter/textfile`.
