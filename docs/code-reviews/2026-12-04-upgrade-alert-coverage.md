# Code review: alert coverage for nightly upgrades (2026-12-04)

Revision reviewed: `934710b` (`main`, "simplify(updates): remove Renovate, keep updates.yml and Dependabot (#952)").

Question: if a nightly `nixos-upgrade.service` fails or stops running, does anything alert?
Review order follows `AGENTS.md`: security first, then KISS, then DRY.

## Summary

| ID | Severity | Type | Title | Status |
| --- | --- | --- | --- | --- |
| F1 | MEDIUM | Security | `deployment-freshness-rules.yml` is never loaded, so the staleness alerts cannot fire | Fixed in this PR |
| F2 | LOW | KISS | `NixOSRevisionDrift` cannot work as designed | Documented, not changed |
| F3 | LOW | KISS | Four more drift rules read metrics nothing writes | Documented, not changed |
| F4 | INFO | DRY | A failed upgrade is already alerted by `SystemdUnitFailed` | No change needed |

## F1. MEDIUM: Staleness alerts are not loaded

- Evidence: `prometheus-server.nix` lists eight rule files in `ruleFiles`. `deployment-freshness-rules.yml`
  is not one of them, so `DeploymentStale` (7 days) and `DeploymentVeryStale` (30 days) have never been
  evaluated. The Grafana fleet-currency dashboard reads the same metric, so the data exists.
- Impact: a host whose upgrade timer silently stopped, or whose upgrades never complete, is not reported.
- Fix: add the file to `ruleFiles` (one line). `promtool check rules` runs at build time through the NixOS
  Prometheus module, and the file is valid YAML.
- Limits: `nixlab_deployment_age_seconds` comes from `drift-monitoring`, which only `r730xd` enables. The
  other four hosts still have no staleness signal. The age is the mtime of `/run/current-system`, which
  the activation script recreates on every `nixos-rebuild switch`, so it should reset nightly even when
  nothing changed. If a no-op upgrade does not reset it, `DeploymentStale` could fire just before a
  weekly change lands; check the first firing before trusting it.

## F2. LOW: `NixOSRevisionDrift` cannot work as designed

- Evidence: it needs `drift-monitoring.expectedRevision`, which is empty on `r730xd`. A fixed value does
  not help: the string is part of the configuration, and a configuration cannot contain its own commit.
  `DeploymentRevisionUnknown` depends on the same option.
- Not changed: removing the option touches `tests/drift-detection.nix` and the module, and CI cannot run
  here. Options for a follow-up: delete both rules and the option, or compare the running revision to the
  tip of `release` at run time with `git ls-remote`.

## F3. LOW: Rules with no emitter

- Evidence: `git grep` finds no writer for `nixlab_drift_unexpected_listeners`,
  `nixlab_drift_firewall_changed`, `nixlab_nftables_ruleset_sha256` or `nixlab_listening_tcp_sockets`.
  The drift script writes `nixlab_drift_unexpected_tcp_ports` and `_udp_ports`, which count ports that
  should be listening but are not. `CriticalServiceFailed` only fires where `criticalUnits` is set, and
  `r730xd` sets none.
- Not changed: documented in KG-20. Delete or implement in a follow-up, one rule at a time.

## F4. INFO: Failed upgrades are already covered

- Evidence: `SystemdUnitFailed` in `prometheus-rules.yml` fires when any unit has `state="failed"` for
  5 minutes. The node-exporter systemd collector runs on all five hosts, including the desktops.
  `FailedSystemUnits` adds a second signal on the three servers.
- Decision: no new alert. A dedicated `nixos-upgrade.service` rule would duplicate `SystemdUnitFailed`.

## Rollout

1. Merge. Prometheus on `r730xd` reloads its rules with the next deployment.
2. Check `http://<r730xd>:9090/rules` for the `deployment-freshness` group.
3. If `DeploymentStale` fires for `r730xd`, run `systemctl list-timers nixos-upgrade.timer` and
   `journalctl -u nixos-upgrade.service` there.

## Rollback

Revert the PR. It changes one list entry and documentation.
