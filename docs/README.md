# Documentation index

Every page under `docs/`, grouped by what you need. For the overview, start with the [repository README](../README.md).

## Start here

| Page | Covers |
|---|---|
| [Getting started](GETTING-STARTED.md) | Clone, evaluate, build and test |
| [Architecture](ARCHITECTURE.md) | Layout, how a host is composed, trust boundaries |
| [Hosts](HOSTS.md) | Inventory, and what every host, server and desktop shares |
| [Flake](FLAKE.md) | Inputs, outputs, and how to add things |
| [Modules](MODULES.md) | Every custom module and its options |
| [Contributing](CONTRIBUTING.md) | Conventions, validation and pull requests |

## Hosts

[navi](hosts/navi.md), [oryx](hosts/oryx.md), [r820](hosts/r820.md), [r730](hosts/r730.md), [r730xd](hosts/r730xd.md). To add one, follow [Host onboarding](HOST-ONBOARDING.md).

## Change and deploy

| Page | Covers |
|---|---|
| [Deployment](DEPLOYMENT.md) | Everyday commands, deploy, verify, roll back |
| [Updates](UPDATES.md) | Where updates come from and how to review them |
| [Flake update automation](FLAKE-UPDATE-AUTOMATION.md) | Setup and repair of the weekly lock update |
| [Testing and CI](TESTING-AND-CI.md) | Checks, workflows and what they do not cover |
| [Cachix](../CACHIX.md) | Binary caches and cache misses |
| [Cache policy](nix-cache.md), [cache hygiene](cachix-hygiene.md) | Rules for adding a cache, and the manual report |

## Security and access

| Page | Covers |
|---|---|
| [Security](SECURITY.md) | Trust model, hardening and assertions |
| [Networking](NETWORKING.md) | Firewall, ports, DNS, TLS and VPN |
| [Secrets](SECRETS.md) | SOPS workflow, rotation and exposure response |
| [Authentication](AUTHENTICATION.md) | How each public service signs people in |
| [Public services](PUBLIC_SERVICES.md) | Baseline for anything behind HAProxy |
| [User management](USER-MANAGEMENT.md) | Accounts and SSH access |
| [USBGuard](USBGUARD.md) | Allowing USB devices on `oryx` |
| [`security/`](security/) | Deploy authorisation, SSH key audit, root-owned secrets and more |
| [Security review](SECURITY-REVIEW.md) | Quarterly checklist |

## Operate and recover

| Page | Covers |
|---|---|
| [Troubleshooting](TROUBLESHOOTING.md) | Symptoms, causes and diagnostic commands |
| [Runbooks](runbooks/README.md) | Step-by-step procedures, by situation |
| [Runbook](RUNBOOK.md) | Alert delivery test |
| [Monitoring](MONITORING.md) | Prometheus, Grafana, Alertmanager and Loki |
| [Desktop monitoring path](monitoring-tailscale-nat.md) | Tailscale routing and NAT for scrapes |
| [Backups](BACKUPS.md) | Restic, Sanoid and restore |
| [Recovery](RECOVERY.md) | SOPS recovery and host rebuild |
| [Disk health](DISK-HEALTH.md) | SMART and pool metrics |
| [Maintenance](MAINTENANCE.md) | Regular checks |

## Applications

[Syncthing](syncthing.md), [Matrix emotes and stickers](matrix-emotes-stickers.md), [Minecraft](minecraft-fabric.md) (disabled), [Urbit MCP](urbit-mcp.md), [OpenCode credentials](secrets/opencode-perplexity.md).

## Problems and history

| Page | Treat as |
|---|---|
| [Known gaps](KNOWN-GAPS.md) | Current ranked problems, each with a KG number |
| [Code review](CODE_REVIEW.md) | Review findings by date |
| [`audits/`](audits/), [`archive/`](archive/README.md) | History. Check the code before relying on a finding |

[`public-endpoints.json`](public-endpoints.json) is read by CI and Prometheus. It is data, not a page.
