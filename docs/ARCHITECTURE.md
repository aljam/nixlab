# Architecture

This page explains what nixlab is, how the repository is organised, and where the trust boundaries are. It is the authoritative description of the layout. Other pages link here instead of repeating it.

- [What nixlab is](#what-nixlab-is)
- [Fleet at a glance](#fleet-at-a-glance)
- [Core technologies](#core-technologies)
- [Repository layout](#repository-layout)
- [How a host is composed](#how-a-host-is-composed)
- [Change lifecycle](#change-lifecycle)
- [Trust boundaries](#trust-boundaries)
- [Conventions that matter](#conventions-that-matter)

## What nixlab is

Nixlab is one Nix flake that defines five NixOS systems for a homelab. The flake also carries the policy that keeps them safe: SOPS secret rules, firewall and exposure assertions, a systemd hardening baseline, Prometheus alert rules, Grafana dashboards, NixOS tests and GitHub Actions workflows. The repository is the only declared source of truth. Anything configured outside it (pfSense, HAProxy, DNS, ISP, router NAT, Tailscale admin, GitHub repository settings) is invisible to the repository and is listed in [Known gaps](KNOWN-GAPS.md).

## Fleet at a glance

| Host | Role | Composition root | Deployed by |
|---|---|---|---|
| `navi` | Desktop (AMD GPU) | `modules/roles/desktop-node.nix` | Local `nixos-rebuild`, plus daily auto-upgrade |
| `oryx` | Laptop (System76, NVIDIA PRIME) | `modules/roles/desktop-node.nix` | Local `nixos-rebuild`, plus daily auto-upgrade |
| `r820` | PostgreSQL and libvirt | `modules/roles/server-core.nix` | `nix run .#deploy`, plus daily auto-upgrade |
| `r730` | ZFS and GPU inference | `modules/roles/server-core.nix`, `storage-node.nix` | `nix run .#deploy`, plus daily auto-upgrade |
| `r730xd` | Media, apps, monitoring, backups | `modules/roles/server-core.nix`, `media-node.nix`, `storage-node.nix` | `nix run .#deploy`, plus daily auto-upgrade |

Per-host detail: [Hosts](HOSTS.md).

```mermaid
flowchart LR
  subgraph Internet
    C[Public clients]
  end
  subgraph Edge["Edge (not in this repo)"]
    PF[pfSense: NAT, DNS, HAProxy TLS]
  end
  subgraph LAN["LAN /24"]
    R730XD["r730xd<br/>apps, Prometheus, Grafana, Loki"]
    R820["r820<br/>PostgreSQL, libvirt"]
    R730["r730<br/>ZFS, Inkling GPU"]
    NAVI[navi]
    ORYX[oryx]
  end
  NAS[("NAS (separate /24)")]
  TS((Tailscale))
  C -->|HTTPS| PF
  PF -->|allowlisted backend ports only| R730XD
  R730XD -->|5432 TLS, r730xd source only| R820
  R730XD -.->|scrape 9100| R820
  R730XD -.->|scrape 9100| R730
  NAVI -->|journal to Loki 3100| R730XD
  NAVI --- TS
  ORYX --- TS
  TS -.->|scrape 9100| R730XD
  NAVI -->|CIFS| NAS
  ORYX -->|CIFS| NAS
  PF -->|inkling 8002, gateway source only| R730
```

## Core technologies

| Technology | Role here | Where |
|---|---|---|
| NixOS (nixos-unstable) | Operating system for all five hosts | `flake.nix` input `nixpkgs` |
| Flakes | Single entry point, pinned inputs, apps, checks | `flake.nix`, `flake.lock` |
| sops-nix, SOPS, age | Secrets at rest and decryption at activation | `.sops.yaml`, `secrets/`, `modules/features/sops.nix` |
| Home Manager, Plasma Manager | User environments for `aljam` (all hosts) and `pervitiner` (`r730`) | `users/` |
| disko | Declarative partitioning and ZFS pools on `r730` and `r730xd` | `hosts/r730*/disko-config.nix` |
| Prometheus, Alertmanager, Grafana, Loki, Alloy, ntfy | Monitoring, alerting and logs | `modules/features/prometheus-*.nix`, `loki.nix`, `log-agent.nix`, `grafana/` |
| Restic, Sanoid, ZFS | Backups and snapshots | `restic-backup.nix`, `sanoid.nix`, `zfs-base.nix` |
| Tailscale | Reaches desktops from the monitoring host | `desktop-node.nix`, `tailscale-health.nix` |
| GitHub Actions | CI, security scans, scheduled checks | `.github/workflows/` |
| Cachix (`aljam`) and other caches | Binary cache | `modules/features/nix-cache.nix`, [Cachix](../CACHIX.md) |
| Deploy tooling | `deploy` and `deploy-plan` flake apps; forced-command SSH deploy user; `system.autoUpgrade` | `flake.nix`, `modules/features/deploy-user.nix`, `automatic-updates.nix` |

There is no Colmena, deploy-rs, devShell, overlay output or NixOS module output in this flake.

## Repository layout

| Path | Purpose |
|---|---|
| `flake.nix` | Inputs, the `mkHost` helper, `nixosConfigurations`, `apps` (`deploy`, `deploy-plan`), `packages` (two VM tests and the installer ISO), `checks` (50), `formatter` |
| `flake.lock` | Pinned inputs. Currently missing the `pulsemeeter` pin ([KG-01](KNOWN-GAPS.md#kg-01-flakelock-is-missing-the-pulsemeeter-pin)) |
| `hosts/<host>/` | Host-specific configuration: `configuration.nix`, `hardware-configuration.nix`, `disko-config.nix` (servers with ZFS), `gaming.nix` (desktops), `stickers/` (`r730xd`) |
| `modules/roles/` | Host archetypes: `common.nix` (all hosts), `server-core.nix`, `desktop-node.nix`, `media-node.nix`, `storage-node.nix` |
| `modules/features/` | 80 entries: one concern per file or directory. Options live under `modules.features.<name>`, `roles.*`, `networking.*` and `services.nixlab.*` |
| `modules/installer/` | The recovery installer image (`packages.x86_64-linux.installer-iso`). Not imported by any host |
| `modules/hardware/` | `dell-poweredge.nix` (IPMI fan control), `navi-desktop.nix`, `system76-laptop.nix` |
| `users/aljam/` | The administrator account: NixOS side `nixos.nix`, Home Manager side `home.nix`, `home-gui.nix`, `modules/` |
| `users/pervitiner/` | Second account, imported by `r730` only |
| `secrets/` | SOPS-encrypted YAML files plus `deploy_authorized_key.pub` and `radio.yaml.example`. Never read or print these |
| `.sops.yaml` | SOPS recipients and per-file creation rules |
| `tests/` | NixOS VM tests, evaluation checks, fixtures. See [Testing and CI](TESTING-AND-CI.md) |
| `scripts/` | CI policy checkers, deploy and recovery helpers, Matrix sticker tools |
| `.github/` | 11 workflows and `dependabot.yml` |
| `requirements-security.txt` | Hash-locked Python dependency (PyYAML) for the policy scripts |
| `docs/` | This documentation. `audits/`, `runbooks/`, `security/`, `code-reviews/` hold dated or procedural material |
| `CACHIX.md`, `AGENTS.md`, `LICENSE.md`, `README.md` | Cache operations, agent rules, GPL-2.0 text, entry page |

Relationships:

- `flake.nix` is the only place that decides which hosts exist and which extra modules each gets.
- `hosts/<host>/configuration.nix` imports roles and features and sets host-specific values. It should stay thin.
- `modules/` contain reusable behaviour. Roles bundle features. Features own options and assertions.
- `users/` define accounts and are added by `mkHost` for every host (`users/aljam/nixos.nix`).
- `secrets/` is consumed only through `sops.secrets` declarations in modules; `.sops.yaml` decides who can decrypt each file.
- `tests/` import modules directly or evaluate real host configurations, and `flake.nix` registers them as checks.

## How a host is composed

`mkHost { hostname, extraModules }` in `flake.nix` calls `lib.nixosSystem` with `specialArgs = { inputs, stablePackages, hostname }`. The module list is:

1. `commonModules`: `modules/features/nix-gc/default.nix`, `modules/roles/common.nix`, `modules/features/deploy-user.nix`, sops-nix, Home Manager, `roles.security.deployUser.enable = true`, and nix-gc settings (Sunday 03:00, keep 4 generations and 14 days).
2. `hosts/<host>/configuration.nix`.
3. `users/aljam/nixos.nix`.
4. `system.configurationRevision = self.rev or self.dirtyRev or ""`.
5. `extraModules`: for `navi` and `oryx` the `desktopModules` list (Plasma Manager, AppImage, overlays for `nix-cachyos-kernel` and `artcraft`, nix-flatpak, NUR, `baloo-portal-compat`, `streamdeck`, `hyprland`, and nix-gc retention raised to 8 generations and 30 days); `nixos-hardware.system76` for `oryx`; disko for `r730` and `r730xd`.

`modules/roles/common.nix` then imports `boot`, `log-agent`, `networking-options`, `nix-cache`, `sops`, `ssh`, `security-policy`, `systemd-hardening`, `audit-logging` and `automatic-updates`, so those apply to every host. Details: [Flake](FLAKE.md) and [Modules](MODULES.md).

## Change lifecycle

```mermaid
flowchart TD
  A[Branch and PR] --> B[ci.yml: format, nix flake check --no-build, eval all hosts]
  A --> C[security.yml: gitleaks, SOPS and SSH policy scripts, full nix flake check]
  B --> D{Required checks pass?}
  C --> D
  D -->|merge| E[main]
  E --> F[ci.yml build-hosts: build 5 hosts, push closures to Cachix]
  E --> G[Daily 04:00 system.autoUpgrade on every host, from main]
  E --> H[Operator runs nix run .#deploy for servers]
```

The branch ruleset on `main` is configured in GitHub, not in this repository. Ruleset `Protect main` is temporarily disabled (read from GitHub on 2026-12-13; not stored in the repository, so it can change without a commit), so the required checks above are not enforced at the moment ([KG-26](KNOWN-GAPS.md#kg-26-github-compromise-equals-fleet-root)). When it was last active (read 2026-12-04) it applied to `refs/heads/main` with no bypass actors. It blocked deletion and non-fast-forward updates, required a pull request with 0 approving reviews (stale approvals dismissed on push), required the status check `Evaluate Nix checks` from GitHub Actions without requiring the branch to be up to date, and required linear history. The repository setting Allow auto-merge is off. Actions workflow permissions default to read and Actions cannot approve pull requests. [Flake update automation](FLAKE-UPDATE-AUTOMATION.md) records the same ruleset.

## Trust boundaries

| Boundary | What crosses it | Control in the repository |
|---|---|---|
| Internet to LAN | HTTPS to public hostnames | HAProxy on pfSense terminates TLS. The servers accept backend ports only from the proxy address (`modules/features/reverse-proxy-backends.nix`). Two Matrix RTC ports are published directly (see [Networking](NETWORKING.md#direct-exposure-exceptions)) |
| LAN to servers | SSH, scrapes, Loki ingest, PostgreSQL | nftables allowlists per source address; SSH key-only; PostgreSQL `hostssl` with SCRAM from one source host |
| Desktop to server | Journals to Loki, Prometheus scrapes over Tailscale | Loki ingest is unauthenticated and open to the whole LAN /24 |
| Operator to server | Deploys | Forced-command key, one `sudo` rule, revision must equal the tip of `main` |
| Repository to hosts | Auto-upgrade | Any commit on `main` becomes the desired state of every host within about a day |
| Secrets | Decryption at activation | Per-file age recipients; owner-only mode `0400`; allowlist for root-owned secrets |
| Tailnet | Desktop metrics | Tailscale ACLs are outside the repository |

Full treatment: [Networking](NETWORKING.md) and [Security](SECURITY.md).

## Conventions that matter

- Fleet facts (addresses, domains, which host is the monitoring server) come from `modules/features/networking-options.nix`. Do not hard-code them in modules. A few places still do ([KG-12](KNOWN-GAPS.md#kg-12-hard-coded-addresses-in-modules)).
- Services bind to `config.networking.servicesBindAddress`, which defaults to the host's fleet address, or to loopback. A wildcard bind is rejected by an assertion in `security-policy.nix`.
- A service that must be reachable through HAProxy adds its port to `networking.proxyBackendPorts`. A port in `networking.internalOnlyPorts` can never be proxied.
- Every `sops.secrets` entry goes through `mkSecret`, which forces mode `0400`. Secrets needing a restart name their `restartUnits`.
- Opt-in systemd sandboxing is `roles.security.systemdHardenedServices`.
- Custom Prometheus metrics are written as `.prom` files into `/var/lib/node-exporter/textfile`.
