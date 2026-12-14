# Security

This page lists the security controls that exist in the repository, what each one protects, and where the boundaries are weak. Network exposure is in [Networking](NETWORKING.md), secrets handling is in [Secrets](SECRETS.md), and the checks that enforce these rules are in [Testing and CI](TESTING-AND-CI.md). Open findings are ranked in [Known gaps](KNOWN-GAPS.md).

Everything here comes from the repository at `main` (`abb49ec`). Pending pull requests are listed in [Pending changes](PENDING-CHANGES.md).

## Contents

- [Trust model](#trust-model)
- [Access control](#access-control)
- [Deployment access](#deployment-access)
- [Automatic upgrades](#automatic-upgrades)
- [Systemd hardening](#systemd-hardening)
- [Policy assertions](#policy-assertions)
- [Logging and audit](#logging-and-audit)
- [Alertmanager](#alertmanager)
- [What must never be committed](#what-must-never-be-committed)
- [Security-relevant CI](#security-relevant-ci)
- [Reporting and incident response](#reporting-and-incident-response)
- [Findings summary](#findings-summary)

## Trust model

| Asset | Who can change it | How a change reaches hosts |
|---|---|---|
| Configuration in `main` | Anyone who can merge to `aljam/nixlab` `main`. Branch protection is not visible from the repository ([KG-26](KNOWN-GAPS.md#kg-26-github-compromise-equals-fleet-root)) | Hosts pull it at 04:00 (plus up to 30 minutes) through `system.autoUpgrade`, or an operator triggers `deploy-rebuild` |
| Secrets in `secrets/*.yaml` | Anyone who holds a recipient key for the file, plus anyone who can merge a change that adds a recipient | Decrypted on activation by `sops-nix` with the host SSH-derived age key |
| Host root | Local `wheel` members through `sudo` with a password; the `deploy` identity through one constrained command | SSH with public keys only |
| pfSense (gateway, HAProxy, DNS, Tailscale subnet router) | Outside the repository | Not applicable |

The main consequence is that a compromise of the GitHub account or of write access to `main` is a compromise of root on every server and desktop. Nothing between the repository and `nixos-rebuild` re-validates the content. CI is the only gate and it runs before merge, not before activation.

## Access control

| Control | Setting | Source |
|---|---|---|
| SSH authentication | Public key only. `PasswordAuthentication = false`, `KbdInteractiveAuthentication = false`, `PermitEmptyPasswords = false` | `modules/features/ssh.nix` |
| Root over SSH | Disabled (`PermitRootLogin = "no"`) | same |
| Who may log in | `AllowGroups`: `wheel`, plus `deploy` when `roles.security.deployUser.enable` is set | same |
| Forwarding | `AllowTcpForwarding`, `AllowAgentForwarding` and `X11Forwarding` are off | same |
| Brute force | `MaxAuthTries = 3`, `LoginGraceTime = 20`, `MaxStartups = 10:30:60`, fail2ban `sshd` jail (5 failures in 10 minutes, 1 hour ban) | same |
| Algorithms | Post-quantum hybrid and curve25519 key exchange, AEAD ciphers, ETM MACs | same |
| Source restriction | 22/tcp only from `192.168.1.0/24` and `100.64.0.0/10`; the deploy key also has `from="192.168.1.0/24,100.64.0.0/10"` ([KG-22](KNOWN-GAPS.md#kg-22-ssh-reachable-from-any-source)) | `modules/features/ssh.nix`, `modules/features/deploy-user.nix` |
| Users | `users.mutableUsers = false`. Users are declared in `users/<name>/nixos.nix` | `ssh.nix`, `users/` |
| Sudo | The assertion in `security-policy.nix` requires `wheelNeedsPassword` whenever sudo is enabled | `security-policy.nix` |

Notes:

- Adding a user to `wheel` grants both SSH login and sudo. Do not extend SSH access without changing the role or the deployment policy. User onboarding is in [User management](USER-MANAGEMENT.md).
- fail2ban limits key probing and connection abuse. It is not a password control because passwords are disabled.
- The `aljam` account takes its password hash from the SOPS secret `aljam_password` (`neededForUsers`). The `pervitiner` account is in `wheel` and has no password setting in `users/pervitiner/nixos.nix`. With `mutableUsers = false` and `wheelNeedsPassword`, sudo is probably unusable for that account. Open question, see [KG-33](KNOWN-GAPS.md#kg-33-pervitiner-has-wheel-but-no-password).

## Deployment access

The `deploy` user (`modules/features/deploy-user.nix`) exists on every host, desktops included, because `commonModules` in `flake.nix` sets `roles.security.deployUser.enable = true`. Only `r820`, `r730` and `r730xd` are in the `deployHosts` list that `nix run .#deploy` targets by default.

| Layer | Enforcement |
|---|---|
| SSH key | Public key from `secrets/deploy_authorized_key.pub`, installed with `command="deploy-rebuild-ssh",restrict` |
| SSH wrapper | `deploy-rebuild-ssh` accepts only `deploy-rebuild switch <40 hex characters>` and re-invokes it through `sudo -n` |
| Sudo rule | `/run/current-system/sw/bin/deploy-rebuild switch <40 hex characters>` with `NOPASSWD`, for the `deploy` user only |
| Rebuild wrapper | Requires `switch` and a 40-character lowercase hash, runs `git ls-remote https://github.com/Aljam/nixlab.git refs/heads/main`, requires the hash to equal the tip, then runs `nixos-rebuild switch --flake git+https://github.com/Aljam/nixlab.git?rev=<hash>#<hostname>` |

The detailed boundary and rationale are in [`security/deploy-authorization.md`](security/deploy-authorization.md). Operator workflow: [Deployment](DEPLOYMENT.md).

What this protects: a stolen deploy key cannot open a shell, forward ports or select a revision other than the current tip of `main`. What it does not protect: a malicious commit already on `main`. Treat the private key file `~/.ssh/nixlab_deploy` (or `NIXLAB_DEPLOY_KEY`) as a credential that can trigger a root rebuild to whatever `main` contains.

Extend the allowed command set only if the deployment workflow needs it, the new command cannot bypass the rebuild policy, and the validation expression stays in one place.

## Automatic upgrades

`modules/features/automatic-updates.nix` is imported through `modules/roles/common.nix`, so every host, desktops included, sets:

```nix
system.autoUpgrade = {
  enable = true;
  flake = "github:Aljam/nixlab/main";
  dates = "04:00";
  randomizedDelaySec = "30min";
  allowReboot = false;
};
```

Assertions fail the build if auto-upgrade is disabled or `allowReboot` is true.

`modules/features/upgrade-rollback.nix` (enabled on the servers) wraps the upgrade in a health gate: a root-owned systemd unit and a small bash script, no new listener, sudo rule or secret. If a critical unit is down after the upgrade, it switches back to the last known-good system and skips that revision until `main` moves. It never acts on a manual deploy ([runbook](runbooks/upgrade-rollback.md)).

Consequences:

- Merging to `main` is a deployment. Every host picks up the tip of `main` the next night, whether or not CI passed on it, without any operator action, in addition to the manual `deploy` flow. See [Two delivery paths](DEPLOYMENT.md#two-delivery-paths).
- The kernel and some services need a manual reboot or restart to take effect. No automatic reboot is configured.
- The trust root is the `main` branch of one GitHub repository plus `flake.lock`. Hosts read `main` directly; there is no release branch. Anyone with write access to `main`, including the flake bot App token, controls every host, and the `Protect main` ruleset is temporarily disabled ([KG-26](KNOWN-GAPS.md#kg-26-github-compromise-equals-fleet-root)). There is no signature verification of commits or of fetched inputs beyond the hashes in the lock file.
- A failing build leaves the host on its previous generation. Look at `journalctl -u nixos-upgrade.service`.

Recommendations, not repository facts: protect `main` with required reviews and required status checks, limit who can push or merge, and require signed commits if the owner wants a stronger boundary than a single account. Facts: the current ruleset on `main` is summarised in [Architecture](ARCHITECTURE.md#change-lifecycle). It is temporarily disabled; when active it required one status check and no reviews, and had no bypass actors.

## Systemd hardening

Services listed in `roles.security.systemdHardenedServices` (`modules/features/systemd-hardening.nix`) receive a `lib.mkDefault` sandbox baseline:

| Setting | Value |
|---|---|
| `NoNewPrivileges`, `PrivateTmp`, `PrivateDevices`, `LockPersonality`, `RestrictRealtime`, `RestrictSUIDSGID` | `true` |
| `ProtectHome`, `ProtectKernelTunables`, `ProtectKernelModules`, `ProtectKernelLogs`, `ProtectControlGroups`, `ProtectClock`, `ProtectHostname` | `true` |
| `ProtectSystem` | `"strict"` |
| `ProtectProc`, `ProcSubset` | `"invisible"`, `"pid"` |
| `UMask` | `"0077"` |

Service modules stay responsible for their own runtime directories, devices, capabilities and users. Before adding a service to the list, check that it starts, reads only its intended secrets and does not need broad filesystem or network access. Override a default only for a documented compatibility reason, with a comment saying what narrower option failed. Do not add a service just to compensate for missing service-local hardening.

The module asserts that every listed name exists in `config.systemd.services`. Because the same module creates an entry for each listed name, the assertion cannot fail. A misspelled unit therefore produces an empty hardened stub instead of an error. Open question, confirm with a scratch evaluation ([Modules observations](MODULES.md#observations)).

## Policy assertions

Assertions turn security rules into evaluation failures. They run when a host is evaluated, which `nix flake check` and the CI host evaluation do for every host.

| Rule | Where |
|---|---|
| SSH password login, root login and keyboard-interactive stay disabled | `ssh.nix` |
| Deploy user requires OpenSSH, `deploy` in `AllowGroups`, key-only auth | `deploy-user.nix` |
| Auto-upgrade stays enabled and never reboots | `automatic-updates.nix` |
| Kernel audit and persistent journal stay enabled | `audit-logging.nix` |
| Internal-only ports (5432, 9090, 9100, 9115, 9093, 3100, 3493, 9199) are never proxied; no duplicate backend ports | `networking-options.nix`, `security-policy.nix` |
| `servicesBindAddress` is never `0.0.0.0` or `::` | `security-policy.nix` |
| Fleet addresses are unique and inside the allowed prefixes | `networking-options.nix` |
| Gaming and Steam firewall rules are not enabled on servers | `security-policy.nix` |
| Sudo requires a password when enabled | `security-policy.nix` |
| Declared SOPS secrets are owned by their expected service (`roles.security.sopsExpectedOwners`) | `security-policy.nix` |
| SOPS files, owners, modes and root-owned allow-list | `sops.nix` |
| PostgreSQL non-loopback rules use `hostssl`; Synapse uses `verify-full` | `postgres.nix`, `matrix-synapse.nix` |
| Loki push endpoints are loopback, HTTPS or an allow-listed host | `log-agent.nix` |
| Alertmanager (9093) and the ntfy relay (9095) are never proxied | `prometheus-alerts.nix` |
| BitTorrent port 6881 stays open (intentional) | `servarr.nix` |

## Logging and audit

- `security.audit` and `security.auditd` are enabled everywhere (`audit-logging.nix`).
- The journal is persistent, capped at 2 GB (`SystemMaxUse`), keeps 1 GB free, and retains 30 days.
- Grafana Alloy forwards the journal to Loki on `r730xd` over plain HTTP on every host ([Loki](NETWORKING.md#loki)). Loki keeps it for 720 hours without authentication.
- Alert delivery goes to an ntfy endpoint configured by the `ntfy-url` secret. Treat that URL as a credential.

## Alertmanager

Alertmanager and its ntfy relay run only on the Prometheus host (`r730xd`). Alertmanager listens on loopback, is excluded from `networking.proxyBackendPorts` and has clustering disabled, so the gossip port 9094 is not used. The relay listens on loopback port 9095.

## What must never be committed

| Item | Reason | Where it belongs |
|---|---|---|
| Decrypted SOPS content, `age` private keys, `sops` key files | They decrypt every secret for a host | Host SSH key and the operator's key store, outside the repository |
| SSH private keys, including `~/.ssh/nixlab_deploy` | A deploy key can trigger a root rebuild | The operator's machine |
| Passwords, API tokens, Tailscale auth keys, Cachix auth tokens, WireGuard keys, ntfy URLs | Direct credentials | `secrets/*.yaml` through SOPS, or GitHub Actions secrets |
| Private IP addresses, ZFS host IDs, disk serial numbers in prose | Not secret by themselves, but they accelerate targeting. Use `networking.fleet` in code and omit them from docs | Nix options |
| Journal or log excerpts with tokens or personal data | Often contain secrets | Redact first |

Rules of thumb:

- Never open or print `secrets/*.yaml` or `.sops.yaml` outside the documented SOPS procedure ([`AGENTS.md`](../AGENTS.md) forbids it for agents).
- Public values are fine: public SSH keys (with descriptive comments, enforced by `scripts/check-ssh-key-comments.py`), public CA certificates, domain names, Cachix public cache names.
- If something sensitive was committed, treat it as exposed and follow [Suspected exposure](SECRETS.md#suspected-exposure). Removing the file from the next commit is not enough because Git history keeps it.

## Security-relevant CI

| Workflow | What it protects |
|---|---|
| `security.yml` | Gitleaks on full history; SHA-pinned actions; SSH key comments; explicit SOPS creation rules; recipient, consistency, usage and host-authorization checks; `check-security-invariants.py` (evaluates `r730xd`); the non-decrypting SOPS recovery drill; `nix flake check` |
| `edge-security.yml` | Daily external check of every URL in `docs/public-endpoints.json` for HTTP status, HSTS and TLS version |
| `image-security.yml` | Weekly Trivy scan of three images: the pinned LiveKit and lk-jwt-service digests, and `bgutil-ytdlp-pot-provider:latest`. No module on `main` references the third image |
| `dependency-triage.yml` | Weekly OSV scan and a check for credential-like content in triage records |
| `vulnerability-scanning.yml` | OSV scan of `flake.lock` on changes and weekly. Fails on any vulnerability |

Full list with triggers and limits: [Testing and CI](TESTING-AND-CI.md).

## Reporting and incident response

- The repository has no `SECURITY.md` at the root and no documented vulnerability-reporting address. Open question: whether the owner wants a private reporting channel.
- Suspected secret exposure: [Secrets, suspected exposure](SECRETS.md#suspected-exposure) and [`runbooks/sops-secret-compromise.md`](runbooks/sops-secret-compromise.md).
- Suspected host compromise: [`runbooks/host-compromise-recovery.md`](runbooks/host-compromise-recovery.md).
- Severity, evidence and tabletop guidance: [`runbooks/incident-severity.md`](runbooks/incident-severity.md), [`runbooks/incident-evidence.md`](runbooks/incident-evidence.md), [`runbooks/incident-tabletop.md`](runbooks/incident-tabletop.md).
- Quarterly review checklist: [`SECURITY-REVIEW.md`](SECURITY-REVIEW.md).
- SSH key audit: [`security/ssh-key-audit.md`](security/ssh-key-audit.md).

## Findings summary

| Finding | Severity | Detail |
|---|---|---|
| GitHub write access equals root on the fleet | High | [KG-26](KNOWN-GAPS.md#kg-26-github-compromise-equals-fleet-root) |
| Loki is unauthenticated, plaintext and open to the LAN /24 | High | [KG-18](KNOWN-GAPS.md#kg-18-loki-is-unauthenticated-and-plaintext) |
| SSH reachable from sources outside the home LAN and Tailscale | Low | [KG-22](KNOWN-GAPS.md#kg-22-ssh-reachable-from-any-source) |
| Homepage is public without authentication | Medium | [KG-24](KNOWN-GAPS.md#kg-24-public-homepage-without-authentication) |
| Mutable `:latest` container images | Medium | [KG-25](KNOWN-GAPS.md#kg-25-mutable-container-image-tags) |
| SOPS recipients broader than consumers | Medium | [KG-09](KNOWN-GAPS.md#kg-09-sops-recipients-broader-than-declared-consumers) |
| Restic repositories are local only | Medium | [KG-04](KNOWN-GAPS.md#kg-04-all-restic-repositories-are-local-to-the-host-they-protect) |
| `scripts/cachix-hygiene.sh` runs `nix store gc` through a backtick | Medium | [KG-02](KNOWN-GAPS.md#kg-02-cachix-hygienesh-runs-nix-store-gc) |
| Private addresses in `docs/monitoring-tailscale-nat.md` | Low | [KG-21](KNOWN-GAPS.md#kg-21-private-addresses-in-documentation) |
