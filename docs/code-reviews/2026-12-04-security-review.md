# Security review: 2026-12-04

Revision reviewed: `f3facf2f119feffa22c15c152c073df299dd769c` (`main`, "feat(desktop): add PulseMeeter (#892)").

Review order follows `AGENTS.md`: security first, then KISS, then DRY. Each fix PR is a separate draft PR that changes one concern.

## Scope and limits

- Reviewed in full or in the relevant parts: `flake.nix`, `modules/features/{deploy-user,ssh,sops,security-policy,systemd-hardening,reverse-proxy-backends,networking-options,postgres,vaultwarden,pgadmin,peertube,matrix-synapse,matrix-rtc,restic-backup,restic-replication,loki,log-agent,node-exporter,prometheus-server,prometheus-alerts,alert-test,radio,drift-monitoring}.nix`, `modules/roles/{common,server-core}.nix`, `hosts/{r730xd,r820}/configuration.nix`, `.github/workflows/*.yml`, `scripts/check-action-pins.py`, and the deploy tests.
- Pattern search only (not read line by line): the remaining `modules/`, `hosts/`, `users/` and `scripts/` files. Not reviewed: `radio-visualizer`, `static-site`, `homepage`, `minecraft-fabric`, `inkling-inference`, `qwen-inference`, `libvirt`, `nas-mount`, `opencode-secret`, `automatic-updates`, `audit-logging`, `host-baseline`, `disk-health`, `grafana/`, and the other shell scripts.
- Out of scope per `AGENTS.md`: `secrets/**`, `*.age`, `.sops.yaml`, `/run/secrets/**`. SOPS recipient and key configuration was not reviewed.
- Validation limits: `nix`, `nixfmt`, `statix` and `shellcheck` were not available in the review sandbox. `nix flake check`, `nix build` and `nix fmt` were not run for any change. Static checks only (bash simulation, `grep`, `scripts/check-action-pins.py`, git history).

## Summary

| ID | Severity | Type | Title | Status |
| --- | --- | --- | --- | --- |
| F1 | HIGH | Security fix | `deploy-plan` performs a real deploy | PR created |
| F2 | MEDIUM | Security fix | Restic verification reads no data and timer delays are invalid | PR created |
| F3 | MEDIUM | Security fix | Weekly OSV scan fails at job setup (bad `upload-artifact` pin) | PR created |
| F4 | MEDIUM | Hardening | Loki is unauthenticated and open to the whole LAN /24 | Manual action |
| F5 | MEDIUM | Hardening | Matrix RTC containers use `:latest` tags and receive a secret | Manual action |
| F6 | LOW | Documentation/test gap | `deploy-status` cannot work and is syntactically broken | Manual action |
| F7 | LOW | Needs investigation | PostgreSQL TLS rotation never reloads the server | Needs investigation |
| F8 | LOW | Security fix (diagnostics) | Wrong SOPS assertion messages | Manual action |
| F9 | LOW | Documentation/test gap | `restic-replication` scaffolding has the same invalid defaults and a broken line continuation | Manual action |
| F10 | INFO | KISS/DRY | Guard logic is duplicated across `deploy`, `deploy-plan`, `deploy-status` | Follow-up after F1 |
| F11 | INFO | Documentation/test gap | Pin checker validates format only; Loki firewall test does not exercise the module rule | Manual action |

## F1. HIGH: `deploy-plan` performs a real deploy

- File: `flake.nix`, `apps.x86_64-linux.deploy-plan` (program `deploy-plan`).
- Evidence: the description says "without connecting or switching", `README.md:55` and `docs/DEPLOYMENT.md:20` say the app "does not connect to hosts". The final loop runs `ssh ... "deploy@${host}" "deploy-rebuild switch ${rev}"`, identical to `deploy`. Introduced by `d318015` (#884), which replaced the non-mutating tail from `a0a7583` (#616).
- Impact: running the documented safe command switches r820, r730 and r730xd to the tip of `origin/main`.
- Fix: print the plan only; extend `tests/deploy-guard.nix`. See PR #911.
- Status: PR created (security).

## F2. MEDIUM: Restic verification reads no data; invalid timer delays

- File: `modules/features/restic-backup.nix` options `randomizedDelay`, `verifyRandomizedDelay`, `verifyDataSubset`, `restoreRandomizedDelay`; verify script `restic check ... --read-data-subset=...`.
- Evidence: defaults are `"*min"`, `"*min"`, `""`, `"*min"`. Commit `1d55a98` (#487) replaced `15m`, `30m`, `10%`, `30m`. An empty `--read-data-subset` skips pack data, so `restic check` only validates structure; `*min` is not a valid systemd time span.
- Impact: weekly verification gives false assurance and timers have no jitter on every host that uses the module (r730xd, r820, navi, oryx).
- Fix: restore the four defaults. See PR #912. Deployment impact: the weekly verify reads about 10% of each repository.
- Status: PR created (security).

## F3. MEDIUM: Weekly OSV scan fails at setup

- Files: `.github/workflows/dependency-triage.yml:49`, `.github/workflows/cachix-hygiene.yml:63`.
- Evidence: two different SHAs pinned for `actions/upload-artifact # v4.6.2`; the tag resolves to `ea165f8d65b6e75b540449e92b4886f43607fa02`. Run `46488327380` failed with "Unable to resolve action ... unable to find version"; the 2026-11-16 and 2026-11-23 runs also failed.
- Impact: the dependency vulnerability scan never runs.
- Fix: pin both to the tag commit. See PR #913. Other pinned actions checked resolve.
- Status: PR created (security).

## F4. MEDIUM: Loki is unauthenticated and open to the LAN /24

- File: `modules/features/loki.nix:37` (`auth_enabled = false`) and `:98` (`ip saddr <lan>.0/24 tcp dport 3100 accept comment "Loki from LAN"`).
- Evidence: `docs/runbooks/loki-remote-access-firewall.md` states direct LAN access still needs host-level restrictions. Port 3100 serves both push and query.
- Impact: any LAN host (or anything NATed to the LAN) can read all journals or inject log lines.
- Recommended fix: restrict `saddr` to the actual log shippers and the proxy (for example `fleet.proxy.ip`, `fleet.r730.ip`, `fleet.r820.ip`, plus any desktop that ships logs). Confirm the real sources with nft counters or Loki distributor logs first.
- Status: manual action. Not automated because an incomplete allowlist would silently stop log shipping and firewall policy changes need operator confirmation.

## F5. MEDIUM: Unpinned Matrix RTC container images

- File: `modules/features/matrix-rtc.nix:88` (`docker.io/livekit/livekit-server:latest`) and `:111` (`ghcr.io/element-hq/lk-jwt-service:latest`). Both receive the `livekit-jwt-env` secret.
- Impact: a compromised or breaking upstream tag changes the running code on next pull; builds are not reproducible.
- Recommended fix: pin by digest. The digests currently running on the host are needed (`podman inspect`), so this cannot be done from the repo alone.
- Status: manual action.
- Related INFO: the module publishes TCP 7881 and UDP 50100-50200 on all interfaces (documented as intentional in the file header). Container port publishing bypasses the NixOS input chain for the TCP port; confirm the pfSense rules are the only gate.

## F6. LOW: `deploy-status` cannot work

- File: `flake.nix`, `deploy-status` (starts line 342).
- Evidence: uses unset variables under `set -u`, a stray `fi` before `esac`, `[[ "$unreachable" > 0 ]]` (string comparison, line 408), and runs `ssh deploy@host "nixos-version --configuration-revision"` even though the deploy key is forced to `deploy-rebuild-ssh`, which only accepts `deploy-rebuild switch <40-hex>`. Docs promise up-to-date/out-of-date/unknown output.
- Impact: non-mutating; the documented status command always fails.
- Recommended fix: decide between removing the app and docs, or adding a read-only verb to the forced-command wrapper (security-sensitive, needs review).
- Status: manual action.

## F7. LOW: PostgreSQL TLS rotation never reloads the server (needs investigation)

- File: `modules/features/postgres.nix:123-172` (`postgresql-tls-cert`, monthly timer at `:174`).
- Evidence: the script replaces `server.key` and `server.crt` with two separate `mv` calls and nothing reloads `postgresql.service`; `ssl_cert_file`/`ssl_key_file` are set at `:110-111`.
- Possible failure: the server keeps the old certificate in memory after rotation until a restart; the key and cert replacement is not atomic as a pair. `scripts/deploy-postgres-cert.sh` exists and was not read, so it is unknown whether a CA-signed certificate is installed over this one and whether this timer could replace it with a self-signed certificate for clients using `verify-full`.
- Status: needs investigation.

## F8. LOW: Wrong SOPS assertion messages

- File: `modules/features/sops.nix:184` (the "group must not be null" assertion reports "SOPS secrets must use owner-only mode 0400.", the message for the mode check at `:191`) and `:216-218` (the undeclared-group assertion says "owners" and prints `undeclaredSecretOwners` instead of `undeclaredSecretGroups`).
- Impact: misleading diagnostics when the assertion fires.
- Status: manual action (message-only change, no behavior change).

## F9. LOW: `restic-replication` scaffolding

- File: `modules/features/restic-replication.nix:47` and `:59` default to `"*min"`; the script has a double-backslash line continuation in a Nix `''` string and unquoted metric label formatting that the backup module already fixed.
- Impact: none while the module is disabled; breaks when enabled.
- Status: manual action; fix when enabling the module.

## F10. INFO: Duplicated deploy guard logic

`deploy`, `deploy-plan` and `deploy-status` repeat about 30 lines of guard logic in `flake.nix`. Extract a single helper only after #911 merges, as a separate `refactor/` PR.

## F11. INFO: Test and check gaps

- `scripts/check-action-pins.py` verifies that refs are 40-hex strings, not that they match the commented tag (this is how F3 passed).
- `tests/loki-firewall.nix` tests a hand-written per-client rule rather than the module's real rule.
- `modules/features/drift-monitoring.nix:22` runs `eval` on a configuration-supplied command string; the module is not enabled on any host and the input is trusted configuration, so this is informational only.

## Positive observations

- Deploy path: forced-command wrapper validates a 40-hex revision, checks the origin tip, and sudo is limited to `deploy-rebuild switch <40 hex>`.
- SSH is key-only with no root login and no forwarding.
- `sops.nix` enforces owner-only modes with a root-owned allowlist; `security-policy.nix` asserts proxy ports, bind address and sudo policy.
- Alertmanager and pgAdmin bind loopback only; Vaultwarden signups are disabled and the admin token comes from a file; Synapse uses `verify-full` database TLS.
- Icecast is bound to loopback with a rendered-secret config; GitHub Actions use SHA pins (apart from F3) with `contents: read` permissions.

## Manual follow-ups needing human confirmation

1. F4: confirm the real Loki client addresses before narrowing the firewall rule.
2. F5: capture running image digests on r730xd.
3. F6: choose between removing and re-implementing `deploy-status`.
4. F7: read `scripts/deploy-postgres-cert.sh` and confirm how the live certificate is managed.
5. F2: confirm the extra weekly I/O from reading 10% of each repository is acceptable on every host.
