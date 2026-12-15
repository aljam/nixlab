# Known gaps and recommendations

Defects, risks, inconsistencies and missing documentation found while documenting `main` at `abb49ec`. Each entry has a stable identifier (KG-NN) that other documents link to. Nothing here is implemented by the documentation change that added this file. Entries are observations with evidence from the repository. Recommendations are marked as such and are suggestions, not decisions.

Findings come from static reading. Nix was not run, no host was inspected, and encrypted secrets were not opened. Where an entry depends on runtime behaviour, it says so and is an open question until verified.

## Contents

- [How to read this page](#how-to-read-this-page)
- [Ranking](#ranking)
- [Entries](#entries)
- [Open questions index](#open-questions-index)

## How to read this page

| Rating | Meaning |
|---|---|
| Impact | What breaks or leaks if the gap bites: High = fleet-wide compromise, data loss or an unrecoverable state; Medium = one service or one host, or reduced assurance; Low = confusion or minor drift |
| Likelihood | Evidence the gap is live now: Certain = the code does it today; Possible = depends on circumstances; Unverified = needs a runtime check |
| Pending PR | An open pull request that changes the situation. It is not merged and not assumed ([Pending changes](PENDING-CHANGES.md)) |

## Ranking

Ranked by impact first, then likelihood, then effort to fix. Effort is a rough guide: S is a few lines, M is a focused pull request, L needs design or an owner action outside the repository.

### High

| Rank | ID | Gap | Impact | Likelihood | Effort | Pending PR |
|---|---|---|---|---|---|---|
| 1 | [KG-26](#kg-26-github-compromise-equals-fleet-root) | Write access to `main` is root on every host within a day | High | Possible | L | Merged [#932](https://github.com/aljam/nixlab/pull/932) adds auto-merge of lock updates |
| 2 | [KG-04](#kg-04-all-restic-repositories-are-local-to-the-host-they-protect) | Every Restic repository sits on the host it protects | High | Certain | M | none open. Merged [#929](https://github.com/aljam/nixlab/pull/929) repaired the disabled replication scripts only |
| 3 | [KG-02](#kg-02-cachix-hygienesh-runs-nix-store-gc) | Resolved: the script no longer runs `nix store gc` | High | Certain | S | none |
| 4 | [KG-01](#kg-01-flakelock-is-missing-the-pulsemeeter-pin) | Resolved: `pulsemeeter` is locked in `flake.lock` | Medium | Certain | S | none |
| 5 | [KG-18](#kg-18-loki-is-unauthenticated-and-plaintext) | Loki is open and plaintext on the LAN | Medium | Certain | M | none |
| 6 | [KG-20](#kg-20-alerts-that-cannot-fire) | Alerts that look protective cannot fire | Medium | Certain | M | Merged [#927](https://github.com/aljam/nixlab/pull/927), [#928](https://github.com/aljam/nixlab/pull/928) and [#939](https://github.com/aljam/nixlab/pull/939) repaired and enabled the host-baseline alerts. [#937](https://github.com/aljam/nixlab/pull/937) removed the HAProxy dashboard only |
| 7 | [KG-03](#kg-03-sanoid-datasets-are-hard-coded-to-mediapool) | Resolved: Sanoid datasets are set per host | Medium | Unverified | S | none |

### Medium

| Rank | ID | Gap | Impact | Likelihood | Effort | Pending PR |
|---|---|---|---|---|---|---|
| 8 | [KG-09](#kg-09-sops-recipients-broader-than-declared-consumers) | Hosts can decrypt secret files they do not use | Medium | Certain | M | none open. Merged [#933](https://github.com/aljam/nixlab/pull/933) removed the unused mail consumers |
| 9 | [KG-22](#kg-22-ssh-reachable-from-any-source) | Resolved: SSH is limited to the home LAN and Tailscale | Medium | Certain | S | none |
| 10 | [KG-25](#kg-25-mutable-container-image-tags) | Public containers pinned by digest; Renovate proposes digest updates | Low | Certain | S | none |
| 11 | [KG-24](#kg-24-public-homepage-without-authentication) | Resolved: Homepage is behind Kanidm forward auth | Medium | Certain | S | none |
| 12 | [KG-05](#kg-05-postgresql-tls-certificate-has-two-writers) | Resolved: the timer only creates a bootstrap certificate when none exists | Medium | Unverified | M | none |
| 13 | [KG-32](#kg-32-ci-gates-are-partly-advisory) | The format job is advisory and PRs never build a host | Medium | Certain | S | none |
| 14 | [KG-27](#kg-27-deploy-tooling-gaps) | Deploy host arguments are unvalidated and first installation is undocumented | Medium | Certain | S | none open. Merged [#918](https://github.com/aljam/nixlab/pull/918) and [#926](https://github.com/aljam/nixlab/pull/926) share the preflight and remove the broken `deploy-status` app |
| 15 | [KG-08](#kg-08-no-secret-rotation-schedule-or-inventory-of-record) | No rotation schedule or inventory | Medium | Certain | M | none |
| 16 | [KG-19](#kg-19-unproven-direct-exposure-of-livekit) | LiveKit 7881/tcp is published on all addresses | Medium | Unverified | S | none |
| 17 | [KG-06](#kg-06-two-fan-controllers-write-the-same-ipmi-register-on-r730) | Two fan controllers on `r730` | Medium | Unverified | S | none |
| 18 | [KG-34](#kg-34-gateway-configuration-is-outside-the-repository) | pfSense, HAProxy and DNS are not in the repository | Medium | Certain | L | none |
| 19 | [KG-38](#kg-38-desktop-disks-are-not-encrypted) | Desktop disks and swap are not encrypted | Medium | Certain | L | none |
| 20 | [KG-23](#kg-23-tailscale-policy-is-undocumented) | Tailscale ACLs and subnet routes are undocumented | Medium | Certain | M | none |
| 21 | [KG-33](#kg-33-pervitiner-has-wheel-but-no-password) | Resolved: the `pervitiner` account was removed | Medium | Unverified | S | none |
| 22 | [KG-30](#kg-30-coverage-limits) | Several checks pass without checking anything | Medium | Certain | M | Merged [#940](https://github.com/aljam/nixlab/pull/940) registered `host-baseline`. Merged [#915](https://github.com/aljam/nixlab/pull/915) added the Loki rule check |
| 23 | [KG-07](#kg-07-smart-coverage-is-one-of-24-disks-on-r730xd) | Resolved: SMART devices are auto-discovered | Medium | Certain | S | none |
| 24 | [KG-16](#kg-16-recyclarr-is-disabled-and-incomplete) | Recyclarr is imported, disabled and empty | Low | Certain | S | none |
| 25 | [KG-37](#kg-37-desktop-kernel-cache-is-not-configured) | Desktop kernel cache is not configured | Low | Unverified | S | none |
| 26 | [KG-36](#kg-36-blackbox-probes-accept-only-http-200) | Probes accept only 200, inventory allows 401 and 302 | Medium | Possible | S | none |

### Low

| Rank | ID | Gap | Impact | Likelihood | Effort | Pending PR |
|---|---|---|---|---|---|---|
| 27 | [KG-11](#kg-11-restartunits-names-that-may-not-match-actual-units) | `restartUnits` names may not match real units | Low | Unverified | S | none |
| 28 | [KG-35](#kg-35-allow-listed-root-secrets-without-declarations) | Allow-listed root secrets without declarations | Low | Certain | S | none open. Merged [#933](https://github.com/aljam/nixlab/pull/933) removed the mail entries |
| 29 | [KG-21](#kg-21-private-addresses-in-documentation) | Private addresses in documentation | Low | Certain | S | none |
| 30 | [KG-39](#kg-39-hyprland-idle-lock-is-not-enabled) | Resolved: `hypridle` and `hyprlock` are enabled in the desktop Hyprland module | Low | Certain | S | none |
| 31 | [KG-13](#kg-13-sops-policy-is-defined-in-three-places) | SOPS policy lives in three places | Low | Certain | M | none |
| 32 | [KG-29](#kg-29-orphan-modules-and-unregistered-tests) | Orphan modules and unregistered tests | Low | Certain | M | Merged [#935](https://github.com/aljam/nixlab/pull/935) removed `pgadmin`. Merged [#927](https://github.com/aljam/nixlab/pull/927), [#928](https://github.com/aljam/nixlab/pull/928) and [#940](https://github.com/aljam/nixlab/pull/940) repaired, enabled and registered `host-baseline`. Merged [#934](https://github.com/aljam/nixlab/pull/934), [#936](https://github.com/aljam/nixlab/pull/936), [#937](https://github.com/aljam/nixlab/pull/937), [#938](https://github.com/aljam/nixlab/pull/938) removed others |
| 33 | [KG-15](#kg-15-ten-placeholder-runbooks) | One placeholder remains: `runbooks/README.md` | Low | Certain | M | none |
| 34 | [KG-10](#kg-10-two-power-managers-on-oryx) | Two power managers on `oryx` | Low | Unverified | S | none |
| 35 | [KG-12](#kg-12-hard-coded-addresses-in-modules) | Literal addresses outside `networking.fleet` | Low | Certain | S | none |
| 36 | [KG-28](#kg-28-hard-coded-host-lists) | Host lists repeated in code | Low | Certain | M | none |
| 37 | [KG-14](#kg-14-duplicated-documentation-and-stale-examples) | Duplicated documents and stale examples | Low | Certain | S | partly fixed here |

## Entries

### KG-01 `flake.lock` is missing the `pulsemeeter` pin

- Status: resolved on `main`. `pulsemeeter` is in the `flake.lock` root inputs. Kept so that links to this identifier still work.
- Former evidence: `flake.nix` declared a `pulsemeeter` input that `flake.lock` did not contain. [#917](https://github.com/aljam/nixlab/pull/917) locked it and was closed without merging.

### KG-02 `cachix-hygiene.sh` runs `nix store gc`

- Status: resolved on `main` by merged [#990](https://github.com/aljam/nixlab/pull/990), which escaped the backticks ([review](code-reviews/kg-02-cachix-hygiene-gc.md)). Kept so that links to this identifier still work.
- Former evidence: `scripts/cachix-hygiene.sh` states in a comment that it never deletes store paths. Two `echo` strings contain backticks inside double quotes. The shell treats the backticks as command substitution, so `nix store gc` is executed whenever the report is written, and the second pair runs `cachix-hygiene/unreferenced-local-paths.txt` as a command. [`cachix-hygiene.md`](cachix-hygiene.md) calls the workflow report-only.
- Impact: garbage-collects the Nix store of whichever machine runs it. On a CI runner this is harmless. On a workstation or host it deletes unreferenced paths. The workflow `cachix-hygiene.yml` runs it on a GitHub-hosted runner by manual dispatch.
- Recommendation: replace the backticks with plain text or escape them. Until then, do not run the script on a machine whose store you care about.

### KG-03 Sanoid datasets are hard-coded to `mediapool`

- Status: resolved on `main` by merged [#995](https://github.com/aljam/nixlab/pull/995). `modules.features.sanoid.datasets` is a per-host option; `r730` snapshots `r730pool/root`, `r730pool/nix` and `r730pool/home`, and `r730xd` snapshots `mediapool/root` and `mediapool/media` ([review](code-reviews/kg-03-sanoid-datasets.md)). Kept so that links to this identifier still work.
- Former evidence: `modules/features/sanoid.nix` snapshots `mediapool/media` and `mediapool/root` by name. `hosts/r730/disko-config.nix` names the pool on `r730` `r730pool`, and `storage-node` imports Sanoid there.
- Impact: unless a `mediapool` pool exists that the repository does not describe, `r730` has no ZFS snapshots. Open question: whether `r730` was meant to run Sanoid at all.
- Recommendation: make the dataset list an option set per host, or remove Sanoid from `r730`. See [`hosts/r730.md`](hosts/r730.md#storage).

### KG-04 All Restic repositories are local to the host they protect

- Evidence: every Restic repository path is on the host being backed up. `restic-replication.nix` would copy repositories elsewhere, but it is imported by no host. Merged [#929](https://github.com/aljam/nixlab/pull/929) repaired its scripts and timer delays and left it disabled.
- Impact: loss of a host, its disks, ransomware or an operator error removes data and its backups together. A backup that shares a failure domain with its source is not a backup against those events.
- Recommendation: choose an off-host target, enable replication or an off-site Restic repository, and test a restore from it ([Backups](BACKUPS.md)).

### KG-05 PostgreSQL TLS certificate has two writers

- Status: resolved on `main` by merged [#996](https://github.com/aljam/nixlab/pull/996). `postgresql-tls-cert` exits without changes when `server.crt` and `server.key` both exist and are non-empty, so it never replaces a deployed certificate; `scripts/deploy-postgres-cert.sh` is the only writer for renewals ([review](code-reviews/kg-05-postgres-cert-ownership.md)). Kept so that links to this identifier still work.
- Former evidence: on `r820`, a timer can replace the PostgreSQL certificate with a self-signed one when the installed certificate is within 30 days of expiry. `scripts/deploy-postgres-cert.sh` installs the real pfSense certificate. Synapse connects with `sslmode = verify-full`, so a self-signed replacement breaks it ([`hosts/r820.md`](hosts/r820.md#tls-certificate)).
- Impact: Matrix stops connecting to its database until the certificate is reinstalled. The alerts `PostgreSQLTLSVerificationFailed` and `PostgreSQLCertificateExpiring*` exist.
- Open question: whether renewal always happens before the 30-day window.
- Recommendation: make one mechanism the writer, or have the timer fail loudly instead of replacing.

### KG-06 Two fan controllers write the same IPMI register on r730

- Evidence: two fan-control units on `r730` set the same duty register with no shared lock ([`hosts/r730.md`](hosts/r730.md#hardware-control)). They run as root without systemd sandboxing.
- Impact: whichever wrote last wins, so a low CPU-driven value can overwrite a high GPU-driven one until the GPU loop writes again. Thermal risk to two Tesla P40 cards.
- Open question: needs observation on the host.
- Recommendation: choose one controller or arbitrate through a single writer.

### KG-07 SMART coverage is one of 24 disks on r730xd

- Status: resolved on `main` by merged [#994](https://github.com/aljam/nixlab/pull/994). `r730`, `r730xd` and `r820` set `modules.features.disk-health.autoDiscover = true`, which adds the devices found by `smartctl --scan-open` at runtime ([review](code-reviews/disk-health-auto-discovery.md)). Kept so that links to this identifier still work.
- Former evidence: `modules.features.disk-health.devices` on `r730xd` lists one device. The host has 24 bays.
- Impact: SMART alerts cannot see a failing disk outside that one. ZFS pool health is collected separately, which narrows but does not remove the gap ([Disk health](DISK-HEALTH.md)).
- Recommendation: list every pool member, or detect devices automatically.

### KG-08 No secret rotation schedule or inventory of record

- Evidence: no file records secret ages, owners or rotation intervals. [`SECRETS.md`](SECRETS.md#declared-secrets) is derived from code, not from an operational record. The incident procedures exist ([`runbooks/sops-secret-compromise.md`](runbooks/sops-secret-compromise.md)), as does a PeerTube rotation guide.
- Impact: credentials live indefinitely. After an incident it is unclear which secrets were exposed and which have been rotated.
- Recommendation: keep a private inventory (name, consumer, last rotation, next due) outside the repository, and add a calendar or alert for it.

### KG-09 SOPS recipients broader than declared consumers

- Evidence: `common.yaml` is decryptable by all five hosts, though only some use each credential. `r820` is a recipient of several files for which it declares no secret ([`SECRETS.md`](SECRETS.md#who-can-decrypt-what), [`hosts/r820.md`](hosts/r820.md)). `r730` is a recipient of `monitoring.yaml` and declares none of it.
- Impact: compromise of one host exposes secrets that host never needed. This weakens the per-host boundary the file split was meant to create.
- Recommendation: move shared credentials into per-consumer files and remove unused recipients, using the [recipient audit](SECRETS.md#recipient-audit). Do it one file per pull request.

### KG-10 Two power managers on oryx

- Evidence: `system76-laptop.nix` disables `services.power-profiles-daemon`. `hosts/oryx/configuration.nix` forces it on with `lib.mkForce true` while `hardware.system76.power-daemon` is also enabled ([`hosts/oryx.md`](hosts/oryx.md#power-and-thermal-management)).
- Open question: whether this is intentional and how the two interact.
- Recommendation: document the intent or pick one.

### KG-11 `restartUnits` names that may not match actual units

- Evidence: `restartUnits` for `livekit-jwt-env` names `livekit.service` and `lk-jwt-service.service`. Containers declared with `virtualisation.oci-containers` are normally `podman-<name>.service` ([`hosts/r730xd.md`](hosts/r730xd.md#observations-and-open-questions)).
- Impact: a secret rotation might not restart the consumer.
- Open question: needs a check on the host with `systemctl list-units`.
- Recommendation: verify names and add a check that every `restartUnits` entry resolves to a unit.

### KG-12 Hard-coded addresses in modules

- Evidence: literal private addresses appear outside `modules/features/networking-options.nix`, the intended source, in `modules/features/homepage.nix`, `inkling-inference.nix`, `postgres.nix`, `prometheus-server.nix`, in `hosts/{r730,r730xd}/configuration.nix` and in `users/aljam/modules/core/{opencode,ssh-agent}.nix`. The addresses are not reproduced here.
- Impact: a renumbering requires finding them all. They may silently diverge from `networking.fleet`.
- Recommendation: read from `networking.fleet.<host>.ip` everywhere.

### KG-13 SOPS policy is defined in three places

- Evidence: `.sops.yaml`, `sopsApprovedFiles` in `modules/features/sops.nix`, and `scripts/sops_policy.py` must agree. The CI scripts catch a mismatch ([Secrets](SECRETS.md#enforcement)).
- Impact: three edits per change. A divergence blocks CI, which is the safe direction.
- Recommendation: generate the Nix and Python views from one source if the maintenance burden grows.

### KG-14 Duplicated documentation and stale examples

- `AGENTS.md` said to write findings to `docs/code-review.md`. The real file is [`CODE_REVIEW.md`](CODE_REVIEW.md). `AGENTS.md` now names `docs/CODE_REVIEW.md`.
- `docs/sops-root-secrets.md` duplicated [`security/sops-root-owned-secrets.md`](security/sops-root-owned-secrets.md) with a placeholder table. It has been deleted.
- [`RECOVERY.md`](RECOVERY.md) used `nix run .#vm -- --run sops-recovery`, which does not exist. Corrected here.
- [`HOST-ONBOARDING.md`](HOST-ONBOARDING.md) used `--target-host root@r730xd`. Root SSH login is disabled. Corrected here.
- [`UPDATES.md`](UPDATES.md) said unattended upgrades must not be enabled, referenced HAProxy on a NixOS host and claimed PR CI builds `navi`. Rewritten.
- [`RUNBOOK.md`](RUNBOOK.md) and [`MONITORING.md`](MONITORING.md) refer to `nixlab-alert-test` and `nixlab-alert-resolve`, which no host installs. Annotated here.
- [`AUTHENTICATION.md`](AUTHENTICATION.md) gave wrong ports for Autobrr and Homepage. Corrected here.
- `docs/MAIL.md` described a mail server that was not enabled. Merged [#933](https://github.com/aljam/nixlab/pull/933) removed it together with the `mail-node` and `ai-node` roles.
- Recommendation: none left from this list.

### KG-15 Ten placeholder runbooks

- Evidence: of the ten files that contained only a `FULL_..._RUNBOOK` marker, nine have since been written. Only `docs/runbooks/README.md` is still a placeholder (`FULL_RUNBOOK_INDEX`). The nix-gc alert rules link to `runbooks/nix-store-hygiene.md`, which now has content.
- Impact: low. The runbook index is only a marker; the alert-to-runbook mapping is in [`runbooks/alert-runbook-map.md`](runbooks/alert-runbook-map.md). The alert-to-runbook mapping is in [`runbooks/alert-runbook-map.md`](runbooks/alert-runbook-map.md).
- Recommendation: write them or delete the files and update links. [Troubleshooting](TROUBLESHOOTING.md) covers the same ground in the meantime.

### KG-16 Recyclarr is disabled and incomplete

- Evidence: `modules/features/recyclarr.nix` is imported by `media-node` and enabled nowhere. It declares only the `radarr_api_key` secret and a hardening list entry. It defines no service, timer or configuration.
- Impact: none today. Enabling it would produce an empty hardened unit and not run Recyclarr.
- Recommendation: finish it or remove the import and the module.

### KG-17 Inert desktop nftables rules

- Status: resolved on `main` by merged [#931](https://github.com/aljam/nixlab/pull/931). Kept so that links to this identifier still work.
- Former evidence: desktops use the default iptables firewall, so `networking.firewall.extraInputRules` does nothing there. `navi`, `oryx` and `desktop-node` carried such a rule for node exporter and imported `reverse-proxy-backends.nix`.
- Now: the rules and the import are gone. `tests/nftables-input-rules.nix` fails a host that sets `extraInputRules` without the nftables backend, so the mistake cannot return unnoticed ([Desktop firewall](NETWORKING.md#desktop-firewall)).

### KG-18 Loki is unauthenticated and plaintext

- Evidence: Loki listens without authentication over HTTP. The firewall rule allows the whole LAN /24 rather than only the five fleet addresses. Alloy ships the full systemd journal of each host ([Loki](NETWORKING.md#loki)).
- Impact: any LAN host can read every host's journal and can push forged log lines. Logs contain sshd, sudo and service output.
- Recommendation: restrict the rule to the five fleet addresses at minimum, then add authentication or TLS (a reverse proxy with basic auth or mTLS). `allowedLokiHosts` already exists as an option.

### KG-19 Unproven direct exposure of LiveKit

- Evidence: `matrix-rtc.nix` publishes 7881/tcp with Podman on all addresses. No NixOS rule opens it, and Podman's network rules may bypass `networking.firewall` ([Container ports](NETWORKING.md#container-ports)).
- Open question: whether the port is reachable from the LAN or beyond, and whether pfSense forwards it. Check with `ss -tlnp` and a connection from another host.
- Recommendation: bind the published port to a specific address or document that the exposure is intended.

### KG-20 Alerts that cannot fire

- Resolved part: merged [#991](https://github.com/aljam/nixlab/pull/991) removed the four upstream-network alerts (DNS unavailable, DNS latency, DHCP unavailable, DHCP pool), which referred to metrics no exporter produced, and their VM test.
- `NixOSRevisionDrift` needs `modules.features.drift-monitoring.expectedRevision`. It is empty on `r730xd`, so it cannot fire. It cannot work as designed: the expected revision is a build-time string and a configuration cannot contain its own commit. A failed nightly upgrade is covered instead by `SystemdUnitFailed`, which watches every unit on every host.
- `deployment-freshness-rules.yml` (`DeploymentStale`, `DeploymentVeryStale`) was never in `prometheus-server.nix` `ruleFiles`, so neither alert could fire. They now load. The age metric exists only on `r730xd`, the one host that enables `drift-monitoring`.
- Five more rules read metrics that nothing in the repository writes: `DeploymentRevisionUnknown` (`nixlab_system_revision`), `UnexpectedListeningSocket` (`nixlab_drift_unexpected_listeners`; the script writes `nixlab_drift_unexpected_tcp_ports` and `_udp_ports`), `FirewallRulesetChanged` (`nixlab_drift_firewall_changed`), `NftablesRulesetDrift` (`nixlab_nftables_ruleset_sha256`) and `ListeningTCPSocketsIncreased` (`nixlab_listening_tcp_sockets`). `CriticalServiceFailed` can only fire where `criticalUnits` is set, and `r730xd` sets none.
- `host-baseline-rules.yml` is loaded on `r730xd`. Its metrics come from `host-baseline`, which merged [#928](https://github.com/aljam/nixlab/pull/928) enabled on the three servers through `server-core`. The collector passed its VM test, but its results on deployed servers are not visible from the repository, so whether these four alerts are quiet or firing is an open question.
- `nixlab-alert-test` and `nixlab-alert-resolve` are referenced by [`RUNBOOK.md`](RUNBOOK.md) and [`MONITORING.md`](MONITORING.md), but `modules/features/alert-test.nix` is enabled only inside the `alert-delivery` VM test. The helpers also ignore `--severity`: the severity is a build-time option, so `--severity critical` as written in the runbook would still send the configured severity.
- Impact: dashboards and alert lists suggest coverage that does not exist. See [Modules observations](MODULES.md#observations).
- Merged [#939](https://github.com/aljam/nixlab/pull/939) aligned the journal alert threshold with the 2 GiB journald cap. Merged [#937](https://github.com/aljam/nixlab/pull/937) removed the HAProxy dashboard and kept its scrape job and five alerts.

### KG-21 Private addresses in documentation

- Evidence: `docs/monitoring-tailscale-nat.md` contains eleven private and Tailscale addresses. A few more appear in `docs/runbooks/loki-remote-access-firewall.md`, `docs/audits/fleet-metadata-schema.md`, `docs/code-reviews/restore-tailscale-monitoring.md` and `docs/security/rotate-peertube-db-password.md`. The repository is public.
- Impact: low on its own, but it hands a mapping of the internal network to anyone who reads it. The task constraint for this documentation was not to reproduce them, and they are not reproduced here.
- Recommendation: replace with `networking.fleet.<host>.ip` references or placeholders. Treat Tailscale addresses as non-public.

### KG-22 SSH reachable from any source

- Status: resolved on `main` by merged [#1191](https://github.com/aljam/nixlab/pull/1191). Kept so that links to this identifier still work.
- Evidence: `modules/features/ssh.nix` sets `services.openssh.openFirewall = false` and accepts 22/tcp only from `networking.sshAllowedSources`, `192.168.1.0/24` and `100.64.0.0/10` (nftables rule on servers, iptables rules on desktops), and the deploy key carries `from="192.168.1.0/24,100.64.0.0/10"` ([Security](SECURITY.md#access-control)).
- Mitigations in the repository: key-only authentication, `MaxAuthTries = 3`, fail2ban, AllowGroups restricted to `wheel` and `deploy`.
- Impact: a vulnerable sshd is now reachable only from the home LAN and the Tailscale range, plus `tailscale0` on desktops, where tailscaled accepts traffic itself.
- Recommendation: done as recommended, keeping console access as the recovery path.

### KG-23 Tailscale policy is undocumented

- Evidence: Tailscale is configured only on desktops, with `useRoutingFeatures = "both"` and `--accept-routes`. ACLs, tags, key expiry and exit-node approvals live in the Tailscale admin console ([Networking](NETWORKING.md#vpn-tailscale)).
- Impact: the repository cannot show who can reach what over the VPN.
- Recommendation: export or describe the tailnet policy somewhere reviewable.

### KG-24 Public Homepage without authentication

- Status: resolved on `main` by merged [#1210](https://github.com/aljam/nixlab/pull/1210). `hosts/r730xd/configuration.nix` enables `modules.features.sso-forward-auth` with `home` in its `upstreams`, so HAProxy sends `home.<domain>` to nginx on 8090, which requires a Kanidm sign-in through oauth2-proxy ([SSO runbook](runbooks/sso.md)). Kept so that links to this identifier still work.
- Former evidence: [`AUTHENTICATION.md`](AUTHENTICATION.md) documents Homepage as unauthenticated and public through the gateway.
- Impact: discloses the list of services and links.
- Recommendation: put it behind authentication or restrict by source at the gateway, or confirm the disclosure is acceptable.

### KG-25 Mutable container image tags

- Evidence: `modules/features/matrix-rtc.nix` now pins LiveKit (`v1.14.0`) and lk-jwt-service (`0.11.0`) by digest, so they change only through a commit. Renovate (`renovate.json`, re-added by [#1199](https://github.com/aljam/nixlab/pull/1199)) proposes updates for digest-pinned images. `image-security.yml` scans weekly with Trivy, and also scans `bgutil-ytdlp-pot-provider`, which no module references.
- Impact: a pull of a new image changes a public service without a review or a lock change.
- Recommendation: bump the pinned digests on a schedule (or let Renovate/Dependabot propose them) and keep `image-security.yml` scanning the same references.

### KG-26 GitHub compromise equals fleet root

- Evidence: every host runs `system.autoUpgrade` against `github:Aljam/nixlab/main` nightly (`modules/features/automatic-updates.nix`). There is no release branch: whatever is on `main` becomes the desired state of every host. The `deploy` identity can also rebuild hosts from the tip of `main`. Nothing verifies a commit signature or re-validates content between the repository and activation ([Security](SECURITY.md#trust-model)). The branch ruleset `Protect main` is configured in GitHub, not in this repository. It is temporarily disabled (read from GitHub on 2026-12-13), so no GitHub rule requires a pull request or a passing check before a commit lands on `main`. When it was last active it required the `Evaluate Nix checks` status, a pull request with no reviews and linear history, and had no bypass actors ([Architecture](ARCHITECTURE.md#change-lifecycle)).
- Impact: anyone able to push to `main`, or who steals a maintainer's GitHub session or token, controls root on all hosts within about a day. Merged [#932](https://github.com/aljam/nixlab/pull/932) adds auto-merge for the weekly lock update once the owner configures its credentials, which widens this while the ruleset is off or its required checks are weak.
- Recommendation: re-enable the ruleset, then require reviews and the `Evaluate Nix checks` status on `main`, require signed commits and hardware-backed authentication on the owner account, and keep the update bot's token narrowly scoped. These are GitHub settings and are not representable in the repository.

### KG-27 Deploy tooling gaps

- Evidence: `deploy` and `deploy-plan` share one `deployPreflight` since merged [#918](https://github.com/aljam/nixlab/pull/918). Neither validates host arguments: `deployTargets` is only the default list, so `nix run .#deploy -- <anything>` passes the argument to `ssh deploy@<anything>`. The broken `deploy-status` app was removed by merged [#926](https://github.com/aljam/nixlab/pull/926). The first-install procedure for a new host is not documented ([Deployment](DEPLOYMENT.md#known-defects), [Host onboarding](HOST-ONBOARDING.md#first-installation-not-documented)).
- Recommendation: validate host names against `deployHosts`. Write down first installation, including how the host's age key reaches the recipient list.

### KG-28 Hard-coded host lists

- Evidence: host names are listed by hand in `ci.yml` (`all_hosts`, `host_paths`), `cache-warm.yml`, `cachix-hygiene.yml`, `modules/features/sops.nix` (`sopsApprovedFiles`), `scripts/sops_policy.py` and `flake.nix` (`deployHosts`).
- Impact: adding a host means editing all of them, and a missed list silently excludes the host from CI or the cache ([Host onboarding](HOST-ONBOARDING.md)).
- Recommendation: derive CI matrices from `nix eval .#nixosConfigurations --apply builtins.attrNames`.

### KG-29 Orphan modules and unregistered tests

- Modules imported by no host: `restic-replication`. Merged [#935](https://github.com/aljam/nixlab/pull/935) removed `pgadmin`. `alert-test` is used only by the `alert-delivery` VM test ([KG-20](#kg-20-alerts-that-cannot-fire)).
- Test files not registered in `flake.nix`: none. `audit-runtime-validation` was deleted because it asserted audit rules the module never defined. Merged [#940](https://github.com/aljam/nixlab/pull/940) registered `host-baseline`.
- Already removed on `main`: `nix-builder` ([#934](https://github.com/aljam/nixlab/pull/934)), `desktop-sync-monitoring`, `nix-hygiene`, `pawtunes`, `reboot-required` and its test ([#936](https://github.com/aljam/nixlab/pull/936)), the HAProxy dashboard module and its test ([#937](https://github.com/aljam/nixlab/pull/937)), `loki-firewall` and both `postgres-dump-verification` tests ([#938](https://github.com/aljam/nixlab/pull/938)), `qwen-inference` ([#921](https://github.com/aljam/nixlab/pull/921)), and the `mail-node` and `ai-node` roles ([#933](https://github.com/aljam/nixlab/pull/933)).
- Recommendation: decide whether `restic-replication` is meant to be enabled ([KG-04](#kg-04-all-restic-repositories-are-local-to-the-host-they-protect)), then re-run the inventory in [Modules](MODULES.md).

### KG-30 Coverage limits

- Evidence and detail: [Coverage limits](TESTING-AND-CI.md#coverage-limits). In short: `restic-replication` and similar checks inspect nothing real, VM tests use synthetic data, and `tests/README.md` listed `host-baseline` as a registered VM test before #940 made that true, and described a run procedure that does not apply (rewritten here).
- Merged: [#915](https://github.com/aljam/nixlab/pull/915) added an evaluation check for the Loki firewall rule.
- Merged: [#940](https://github.com/aljam/nixlab/pull/940) registered the `host-baseline` VM test as a flake check (50 checks).
- Recommendation: make checks assert that their subject exists, and prefer checks that fail when a feature is enabled nowhere.

### KG-31 Update automation is split across three tools

- Status: resolved on `main` once this change merges. Kept so that links to this identifier still work.
- Former evidence: `updates.yml`, `renovate.json` and `.github/dependabot.yml` all updated dependencies, and Renovate's `lockFileMaintenance` automerged. Whether the Renovate app was installed was not visible.
- Now: `updates.yml` owns `flake.lock` ([#932](https://github.com/aljam/nixlab/pull/932) made it open its pull request with an App or PAT token) and Dependabot owns GitHub Actions versions ([Updates](UPDATES.md#update-sources)). `renovate.json` was later re-added by [#1199](https://github.com/aljam/nixlab/pull/1199) for digest-pinned container images only (`custom.regex`, no automerge), so it does not overlap with the other two.

### KG-32 CI gates are partly advisory

- Evidence: the `format` job in `ci.yml` sets `continue-on-error: true`. Pull requests only evaluate hosts and never build them. The only required status check is `Evaluate Nix checks` (ruleset read from GitHub on 2026-12-04), so the `format` job does not gate merges ([Workflows](TESTING-AND-CI.md#github-workflows)).
- Impact: formatting can regress, and a package build failure appears only after merge, where the nightly upgrade then tries it on each host.
- Recommendation: make `format` blocking, and build at least one server and one desktop closure on pull requests that change shared code.

### KG-33 `pervitiner` has wheel but no password

- Status: resolved on `main` by merged [#1019](https://github.com/aljam/nixlab/pull/1019), which removed the `pervitiner` account and `users/pervitiner/`. Kept so that links to this identifier still work.
- Former evidence: `users/pervitiner/nixos.nix` puts the user in `wheel` and sets no password. `users.mutableUsers = false`, and sudo requires a password for wheel.
- Former evidence: `pervitiner` was imported only by `r730` (`hosts/r730/configuration.nix`). Its key is an ECDSA key. `scripts/check-ssh-key-comments.py` only inspects quoted strings that begin with `ssh-`, so this key and any `ecdsa-sha2-*` or `sk-*` key in `users/**/*.nix` is not checked. The key comment does not name the account.
- Impact: probably an account that cannot use sudo, and one whose purpose the repository does not state. A key the CI check cannot see is also an inventory gap.
- Open question: whether the account is in use, and by whom.
- Recommendation: document the purpose, remove `wheel`, or add a password secret.

### KG-34 Gateway configuration is outside the repository

- Evidence: pfSense provides the gateway, DNS, HAProxy TLS termination, public routing, and the Tailscale subnet router. Its rules and certificates are not in this repository ([Networking](NETWORKING.md#trust-zones)).
- Impact: the repository cannot show what is actually exposed or reproduce the edge after a failure. Several documents here describe pfSense behaviour as assumed.
- Recommendation: keep an exported, secret-free description of the rules, HAProxy backends and DNS overrides, in a private or public repository as appropriate, and link it here.

### KG-35 Allow-listed root secrets without declarations

- Evidence: `roles.security.sopsAllowedRootSecrets` in `modules/roles/common.nix` includes `icecast_relay_password`, which no module declares; `icecast_admin_password` and `icecast_source_password`, which `radio.nix` declares with the non-root owner `icecast` ([Root-owned secrets](SECRETS.md#root-owned-secrets)). Merged [#933](https://github.com/aljam/nixlab/pull/933) already removed the mail entries `smtp_relay_password` and `mail_password_aljam` together with the unused `mail-node.nix`.
- Impact: an allow-list entry for a secret that does not exist is a latent permission for a future root-owned secret.
- Recommendation: remove allow-list entries with no declaration.

### KG-36 Blackbox probes accept only HTTP 200

- Evidence: the Blackbox module `http_2xx` has `valid_status_codes = [ 200 ]`. `docs/public-endpoints.json` allows `[200, 401]` and `[200, 302]` for several endpoints, and `edge-security.yml` uses the inventory.
- Impact: a service that correctly answers 401 or 302 can trip `PublicEndpointDown`, or the two checks disagree.
- Open question: whether Prometheus probes use the inventory's expected statuses. Verify on `r730xd`.
- Recommendation: derive the probe's accepted codes from the inventory.

### KG-37 Desktop kernel cache is not configured

- Evidence: `desktop-node` uses the CachyOS kernel from `nix-cachyos-kernel`. `modules/features/nix-cache.nix` does not list that maintainer's cache. Earlier documentation told operators to pass it by hand ([Cachix](../CACHIX.md#desktop-kernel-cache)).
- Impact: a desktop rebuild may compile the kernel locally and run out of space.
- Open question: whether `aljam` or `cache.nixos.org` already contains the kernel.
- Recommendation: if a desktop compiles the kernel, add the maintainer's substituter and key to `nix-cache.nix` after confirming them against upstream.

### KG-38 Desktop disks are not encrypted

- Evidence: neither `hosts/navi/hardware-configuration.nix` nor `hosts/oryx/hardware-configuration.nix` declares LUKS. Both mount Btrfs and a vfat boot partition, and use a plain swap partition (`swapDevices` with a `by-uuid` device). Lanzaboote Secure Boot protects the boot chain, not the data ([Secure Boot](runbooks/secure-boot.md)).
- Impact: anyone holding a desktop disk can read `/home`. The local Restic repository of the `/home` backup sits on the same disk, so it is exposed too. `oryx` is a laptop, so loss or theft is the realistic case. Hibernation is not configured (no resume device), which is the safe state while swap is unencrypted: a hibernation image would write memory, secrets included, to the clear.
- Recommendation: encrypt the disks at the next reinstall and put swap inside the encrypted volume. Converting an existing Btrfs install in place is not a repository change. This is a recommendation, not a decision.
- How-to: start with `oryx`, the laptop. Follow the [LUKS migration runbook](runbooks/luks-migration.md): prove a Restic restore from a copy that is not on the disk, reinstall with LUKS on root and swap inside it, enroll the disk key in the TPM only after Secure Boot is in user mode (`systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7`), keep a recovery passphrase offline, then restore `/home`. Keep the old disk until the new install has run a backup. `navi` second.

### KG-39 Hyprland idle lock is not enabled

- Status: resolved on `main`. `users/aljam/modules/desktop/hyprland.nix`, imported by `home-gui.nix`, enables `programs.hyprlock` and `services.hypridle` (lock after 1800 seconds and before sleep). The unreferenced `hyprland-rice.nix` was deleted by [#1225](https://github.com/aljam/nixlab/pull/1225). Kept so that links to this identifier still work.
- Former evidence: `hypridle` and `hyprlock` are configured only in `users/aljam/modules/desktop/hyprland-rice.nix`, which nothing imports ([2026-12-04 review](code-reviews/2026-12-04-kiss-dry-review.md)). Evaluating `home-manager.users.aljam.services.hypridle.enable` and `programs.hyprlock.enable` gives `false` on both `navi` and `oryx`. `modules/features/hyprland.nix` still sets `security.pam.services.hyprlock`, and the active `hyprland.nix` has no lock binding.
- Impact: a Hyprland session never locks by itself. The Plasma session is a separate case. This repository does not declare a Plasma screen locker, so KDE's own default applies, and it was not checked on a host.
- Open question: which session each desktop runs day to day.
- Recommendation: if Hyprland is used on its own, add a small idle-lock module to `home-gui.nix` and drop the copy in the unreferenced file. If it is not, remove the unused PAM entry. Either way, test the unlock on the machine before relying on it.

## Open questions index

Questions the repository cannot answer. Each needs a person or a host.

| Question | Where | KG |
|---|---|---|
| Branch ruleset: was one required check, no reviews, no bypass (read 2026-12-04); read as disabled on 2026-12-13. Is auto-merge allowed in repository settings? | GitHub settings | KG-26, KG-32 |
| Does `r730` have a `mediapool` pool? | Host | KG-03 |
| Do the two `r730` fan controllers conflict? | Host observation | KG-06 |
| Does a rotation restart the real unit for `livekit-jwt-env`? | Host | KG-11 |
| Is 7881/tcp reachable beyond the host? | Host and pfSense | KG-19 |
| Do Prometheus probes use the inventory's expected statuses? | `r730xd` | KG-36 |
| Does a normal desktop rebuild find the CachyOS kernel in a cache? | A desktop | KG-37 |
| What is the first-install procedure for a new host? | Owner | KG-27 |
| Which session does each desktop run day to day, and does Plasma lock on idle? | Owner, on a desktop | KG-39 (Hyprland part resolved) |
| Which stale Qwen, mail and pgAdmin entries remain in encrypted secrets? | Owner, with SOPS | [Pending changes](PENDING-CHANGES.md#stale-encrypted-secrets) |
