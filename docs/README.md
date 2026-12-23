# Documentation index

Start with the [repository README](../README.md) for the overview. This page lists every document under `docs/`, says which one is authoritative for each topic, and marks the ones that are placeholders or have known problems.

Documentation describes `main` at `abb49ec` from static reading. Behaviour proposed by open pull requests is collected in [Pending changes](PENDING-CHANGES.md).

## Contents

- [Find the right page](#find-the-right-page)
- [Core documentation](#core-documentation)
- [Operational documents](#operational-documents)
- [Host pages](#host-pages)
- [Directories](#directories)
- [Placeholders and known problems](#placeholders-and-known-problems)
- [Documentation conventions](#documentation-conventions)

## Find the right page

| I want to | Go to |
|---|---|
| Understand what nixlab is and how it is built | [README](../README.md), [Architecture](ARCHITECTURE.md) |
| Clone, build and test | [Getting started](GETTING-STARTED.md) |
| Know which host does what | [Hosts](HOSTS.md), then [`hosts/`](#host-pages) |
| Add a host, module, user, service or secret | [Flake architecture](FLAKE.md#how-to-add-things-safely), [Host onboarding](HOST-ONBOARDING.md) |
| Understand an option or module | [Modules](MODULES.md) |
| Deploy, verify or roll back | [Deployment](DEPLOYMENT.md), [Updates](UPDATES.md) |
| Add, rotate or recover a secret | [Secrets](SECRETS.md) |
| Check what is exposed and why | [Networking](NETWORKING.md), [Security](SECURITY.md), [Public services](PUBLIC_SERVICES.md) |
| Interpret a CI result or run a test | [Testing and CI](TESTING-AND-CI.md) |
| Fix a cache or build problem | [Cachix](../CACHIX.md), [Troubleshooting](TROUBLESHOOTING.md#cachix-and-cache-issues) |
| Debug something that is broken | [Troubleshooting](TROUBLESHOOTING.md) |
| Turn on Secure Boot on a desktop | [`runbooks/secure-boot.md`](runbooks/secure-boot.md) |
| Allow or block a USB device on the laptop | [`USBGUARD.md`](USBGUARD.md) |
| Pair Syncthing across desktops, the hub and the Steam Deck | [`syncthing.md`](syncthing.md) |
| Respond to an alert | [`runbooks/alert-runbook-map.md`](runbooks/alert-runbook-map.md), [Runbook](RUNBOOK.md) |
| Recover from loss or compromise | [Recovery](RECOVERY.md), [`runbooks/host-compromise-recovery.md`](runbooks/host-compromise-recovery.md), [`runbooks/sops-secret-compromise.md`](runbooks/sops-secret-compromise.md) |
| Contribute a change | [Contributing](CONTRIBUTING.md) |
| See what is wrong or missing | [Known gaps](KNOWN-GAPS.md) |

## Core documentation

Written as one set. Each concept has one authoritative page and the others link to it.

| Document | Authoritative for |
|---|---|
| [`../README.md`](../README.md) | Overview, hosts and roles, technologies, quick start |
| [`ARCHITECTURE.md`](ARCHITECTURE.md) | Repository layout, composition of a host, diagram |
| [`GETTING-STARTED.md`](GETTING-STARTED.md) | Prerequisites, clone, inspect, build, test |
| [`FLAKE.md`](FLAKE.md) | Inputs, outputs, host definitions, adding things safely |
| [`HOSTS.md`](HOSTS.md) | Host inventory, roles, shared server and desktop stacks |
| [`hosts/`](#host-pages) | One page per host |
| [`MODULES.md`](MODULES.md) | Every custom module: options, defaults, dependencies, observations |
| [`SECRETS.md`](SECRETS.md) | SOPS workflow, who decrypts what, rotation, exposure response |
| [`NETWORKING.md`](NETWORKING.md) | Firewall, ports, DNS, TLS, VPN, trust boundaries, risk register |
| [`SECURITY.md`](SECURITY.md) | Trust model, access control, hardening, assertions, what must never be committed |
| [`DEPLOYMENT.md`](DEPLOYMENT.md) | The two delivery paths, deploy, verify, roll back |
| [`UPDATES.md`](UPDATES.md) | Lock-file updates, update automation |
| [`FLAKE-UPDATE-AUTOMATION.md`](FLAKE-UPDATE-AUTOMATION.md) | Token, repository settings and troubleshooting for the weekly lock update ([#932](https://github.com/aljam/nixlab/pull/932)) |
| [`../CACHIX.md`](../CACHIX.md) | Binary caches, CI cache pushes |
| [`TESTING-AND-CI.md`](TESTING-AND-CI.md) | Checks, tests, workflows, coverage limits |
| [`TROUBLESHOOTING.md`](TROUBLESHOOTING.md) | Symptoms, causes, diagnostic commands |
| [`CONTRIBUTING.md`](CONTRIBUTING.md) | Conventions, validation, pull requests |
| [`KNOWN-GAPS.md`](KNOWN-GAPS.md) | Ranked gaps and recommendations (KG-01 to KG-39) |
| [`PENDING-CHANGES.md`](PENDING-CHANGES.md) | Pull requests merged since the documentation baseline, and owner follow-ups |

## Operational documents

Written before the core set. Their statements were checked against the code where noted in [Known gaps](KNOWN-GAPS.md#kg-14-duplicated-documentation-and-stale-examples).

| Document | Topic | Note |
|---|---|---|
| [`AUTHENTICATION.md`](AUTHENTICATION.md) | Authentication boundary of each public service | Port numbers corrected |
| [`BACKUPS.md`](BACKUPS.md) | Restic, Sanoid, restore | Restic repositories are local to each host ([KG-04](KNOWN-GAPS.md#kg-04-all-restic-repositories-are-local-to-the-host-they-protect)) |
| [`DISK-HEALTH.md`](DISK-HEALTH.md) | SMART and pool health metrics | |
| [`HOST-ONBOARDING.md`](HOST-ONBOARDING.md) | Adding or rebuilding a host | First install is not documented ([KG-27](KNOWN-GAPS.md#kg-27-deploy-tooling-gaps)) |
| [`MAINTENANCE.md`](MAINTENANCE.md) | Regular maintenance checks | |
| [`MONITORING.md`](MONITORING.md) | Prometheus, Grafana, Alertmanager, Loki, drift | Alert-test helper is not installed on any host ([KG-20](KNOWN-GAPS.md#kg-20-alerts-that-cannot-fire)) |
| [`PUBLIC_SERVICES.md`](PUBLIC_SERVICES.md) | Security baseline for services behind pfSense HAProxy | |
| [`RECOVERY.md`](RECOVERY.md) | SOPS recovery and rebuild | Corrected commands |
| [`RUNBOOK.md`](RUNBOOK.md) | Alert delivery test and general runbook | Alert-test helper is not installed on any host |
| [`USER-MANAGEMENT.md`](USER-MANAGEMENT.md) | Declarative users | |
| [`CODE_REVIEW.md`](CODE_REVIEW.md) | Findings from an earlier repository review | |
| [`SECURITY-REVIEW.md`](SECURITY-REVIEW.md) | Quarterly dry-run review checklist | |
| [`cachix-hygiene.md`](cachix-hygiene.md) | The manual Cachix hygiene report | The earlier script defect is fixed ([KG-02](KNOWN-GAPS.md#kg-02-cachix-hygienesh-runs-nix-store-gc)) |
| [`nix-cache.md`](nix-cache.md) | Substituter and key policy in `nix-cache.nix` | |
| [`matrix-emotes-stickers.md`](matrix-emotes-stickers.md) | MSC2545 emote and sticker packs | |
| [`minecraft-fabric.md`](minecraft-fabric.md) | Fabric Minecraft server module | |
| [`USBGUARD.md`](USBGUARD.md) | USBGuard usage and recovery on `oryx` | |
| [`syncthing.md`](syncthing.md) | Syncthing pairing, GUI access, LAN and Tailscale sync | | |
| [`monitoring-tailscale-nat.md`](monitoring-tailscale-nat.md) | Tailscale subnet routing for monitoring | Contains private addresses ([KG-21](KNOWN-GAPS.md#kg-21-private-addresses-in-documentation)) |
| [`public-endpoints.json`](public-endpoints.json) | Inventory read by `edge-security.yml`, Prometheus probes and a check | Machine-readable, not prose |

## Host pages

| Host | Role | Page |
|---|---|---|
| `r730xd` | Media, apps, monitoring, logs, local backups | [`hosts/r730xd.md`](hosts/r730xd.md) |
| `r820` | PostgreSQL for Matrix Synapse and PeerTube; libvirt | [`hosts/r820.md`](hosts/r820.md) |
| `r730` | Qwen4 LLM inference with two Tesla P40 GPUs (Inkling disabled); ZFS mirror pool | [`hosts/r730.md`](hosts/r730.md) |
| `navi` | Desktop, AMD GPU | [`hosts/navi.md`](hosts/navi.md) |
| `oryx` | System76 laptop, NVIDIA PRIME | [`hosts/oryx.md`](hosts/oryx.md) |

The role column is a summary. [Hosts](HOSTS.md) is authoritative.

## Directories

| Directory | Contents | Treat as |
|---|---|---|
| [`audits/`](audits/) | 25 point-in-time audits: access control, backups, TLS, drift, exposure, host baseline, PostgreSQL isolation and others | Historical evidence. Verify against current code before relying on a finding. [`audits/documentation-links.md`](audits/documentation-links.md) is the earlier link audit |
| [`archive/`](archive/README.md) | Superseded documents kept for history (earlier radio review iterations) | Historical only |
| [`runbooks/`](runbooks/) | Alert, recovery, incident and rotation procedures | Operational. See [placeholders](#placeholders-and-known-problems) |
| [`security/`](security/) | Deploy authorisation boundary, public-service exposure, root-owned secrets, SSH key audit, dependency triage, PeerTube password rotation | Authoritative for those topics. Linked from [Security](SECURITY.md) |
| [`secrets/`](secrets/) | Per-secret operator notes (`opencode-perplexity.md`) | Operational. No secret values |
| [`radio/`](radio/) | Example playlists (`*.example.m3u`) for the radio stream | Examples |

## Placeholders and known problems

One file under `docs/runbooks/` is still a placeholder: `README.md`, which consists of a single `FULL_RUNBOOK_INDEX` marker line. The nine runbooks that were placeholders before have been written ([KG-15](KNOWN-GAPS.md#kg-15-ten-placeholder-runbooks)). The alert-to-runbook mapping is in [`runbooks/alert-runbook-map.md`](runbooks/alert-runbook-map.md).

Other problems are ranked in [Known gaps](KNOWN-GAPS.md).

## Documentation conventions

- One authoritative page per concept. Link to it instead of repeating it.
- Never include secret values, private IP addresses, WWNs, ZFS host IDs, age or SSH keys. Refer to `networking.fleet.<host>.ip` and to secret names instead ([Contributing](CONTRIBUTING.md#documentation-conventions)).
- Use exact paths, option names and commands. Mark anything uncertain as an open question.
- State what is a repository fact and what is a recommendation.
