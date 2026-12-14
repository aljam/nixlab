# Code review: automatic rollback of a bad nightly upgrade (2026-12-13)

Revision reviewed: `77a3ade5` (`main`, "ups: NUT monitoring and clean shutdown for the rack UPS (#1203)").

Review order follows `AGENTS.md`: security first, then KISS, then DRY. One concern: a nightly `nixos-upgrade` can leave a host broken and nothing reverts it.

## Summary

| ID | Severity | Type | Title | Status |
| --- | --- | --- | --- | --- |
| F1 | MEDIUM | Reliability | A bad upgrade stays applied and is re-applied every night | Fixed in this PR (r820 only) |
| F2 | LOW | Safety | The same tool must not undo a manual deploy | Designed in |
| F3 | INFO | Rollout | Three hosts cannot enable it in one PR | r730 and r730xd are follow-ups |

## F1. MEDIUM: nothing notices a broken upgrade

- Evidence: `automatic-updates.nix` runs `nixos-rebuild switch` with `allowReboot = false`. If a service fails to start afterwards, only `SystemdUnitFailed` fires (after 5 minutes, for a unit that is in the failed state); the host stays on the new generation and the next night's run is a no-op on the same broken revision.
- Impact: an unattended broken upgrade of r820 takes PostgreSQL (Matrix and PeerTube databases) and Forgejo down until someone notices.
- Fix: `upgrade-rollback.nix`. A health check after `nixos-upgrade` (and at boot) switches back to the system that was healthy before the upgrade, marks the bad commit so the next run skips it, and alerts.
- Why this shape: the logic is one auditable bash script (`set -euo pipefail`, shellcheck-clean) hooked to `nixos-upgrade` with systemd's `ExecCondition`, `ExecStartPre`, `OnSuccess` and `OnFailure`, so nothing else about the upgrade changes and a failure of the hooks cannot stop an upgrade. The security CI jobs are untouched.

## F2. LOW: scope of what may be rolled back

- Decision: only upgrades started by `nixos-upgrade` (the `prepare` step sets the flag). A manual `deploy-rebuild` is watched by the operator and is never reverted. A switch during the settle wait cancels the check.
- The rollback target is the system recorded healthy right before the upgrade, not "the previous generation".
- It never loops: the bad commit is recorded before the switch, the gate skips it until `main` moves, and the flag is cleared first.
- Rollback privileges: runs as root from a systemd unit; no new network listener, no new sudo rule, no secret.

## F3. INFO: one host per PR

`AGENTS.md` allows one host's behaviour to change per PR. The module is imported everywhere but disabled by default; only r820 enables it. Enabling it on r730 and r730xd is one line each. Desktops are left off on purpose ([runbook](../runbooks/upgrade-rollback.md)).
