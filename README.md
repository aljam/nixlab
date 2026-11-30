# Nixlab

[![CI](https://github.com/Aljam/nixlab/actions/workflows/ci.yml/badge.svg)](https://github.com/Aljam/nixlab/actions/workflows/ci.yml)
[![Security](https://github.com/Aljam/nixlab/actions/workflows/security.yml/badge.svg)](https://github.com/Aljam/nixlab/actions/workflows/security.yml)
[![License](https://img.shields.io/github/license/Aljam/nixlab?label=license)](LICENSE.md)
[![Flake](https://img.shields.io/badge/Nix-Flake-5277C3?logo=nixos&logoColor=white)](flake.nix)
[![SOPS](https://img.shields.io/badge/secrets-SOPS%20%2B%20age-2F855A?logo=gnuprivacyguard&logoColor=white)](https://github.com/getsops/sops)
[![Home Manager](https://img.shields.io/badge/Home-Manager-7EBB4B?logo=nixos&logoColor=white)](https://github.com/nix-community/home-manager)

Nixlab is a declarative, reproducible, GitOps-driven multi-machine homelab infrastructure managed entirely via a unified Nix flake.

## Services

| Area | Services |
|---|---|
| Media | Jellyfin, Seerr, PeerTube |
| Downloads | Sonarr, Radarr, Prowlarr, Bazarr, Lidarr, qBittorrent, Autobrr, Recyclarr |
| Identity / communication | Vaultwarden, Matrix Synapse, Matrix RTC |
| Monitoring | Prometheus, Grafana, Alertmanager, node_exporter, Blackbox exporter |

## Hosts

| Host | Role |
|---|---|
| `navi` | Desktop |
| `oryx` | Desktop |
| `r820` | Server |
| `r730` | Server |
| `r730xd` | Server |

## Deployment

Deployments are performed through the `deploy` app:

```bash
nix run .#deploy -- [host ...]
```

The deploy app refuses to run from a dirty Git working tree, requires a full commit SHA, verifies that `HEAD` matches `origin/main`, runs `nix flake check`, and deploys only the declared hosts.

## Deployment Plan

Before deploying, preview the revision and hosts that `deploy` would target:

```bash
nix run .#deploy-plan
```

To plan a specific host:

```bash
nix run .#deploy-plan -- r820
```

The `deploy-plan` app applies the same repository and revision guards as `deploy`, runs `nix flake check`, and prints the selected hosts. It does not connect to hosts or run `deploy-rebuild switch`.

## Deployment Status

Check whether deploy hosts are running the current `origin/main` revision:

```bash
nix run .#deploy-status
```

To check a specific host:

```bash
nix run .#deploy-status -- r820
```

The `deploy-status` app reports `up-to-date`, `out-of-date`, or `unknown` for each selected host. It connects to hosts to read their active configuration revision, but does not switch, upgrade, or reboot them.

## Documentation

- `docs/ARCHITECTURE.md`
- `docs/DEPLOYMENT.md`
- `docs/NETWORKING.md`
- `docs/SECURITY.md`
- `docs/RECOVERY.md`
- `docs/PUBLIC_SERVICES.md`
- `docs/AUTHENTICATION.md`
