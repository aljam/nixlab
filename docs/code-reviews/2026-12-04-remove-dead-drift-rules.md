# Code review: remove dead drift rules and `expectedRevision` (2026-12-04)

Builds on the findings in [`2026-12-04-upgrade-alert-coverage.md`](2026-12-04-upgrade-alert-coverage.md).
Review order follows `AGENTS.md`: security first, then KISS, then DRY.

## Summary

| ID | Severity | Type | Title | Status |
| --- | --- | --- | --- | --- |
| F1 | LOW | KISS | Six alert rules read metrics that nothing writes | Fixed in this PR |
| F2 | LOW | KISS | `expectedRevision` and `revisionCommand` cannot work and add an `eval` | Fixed in this PR |
| F3 | INFO | Security | Nothing watches for a dirty revision, new listeners or nftables changes | Documented |

## F1. LOW: Rules that cannot fire

- Evidence: `git grep` finds no writer for the metrics each rule reads.

| Rule | File | Metric it reads |
| --- | --- | --- |
| `NixOSRevisionDrift` | `drift-rules.yml` | `nixlab_drift_revision_mismatch`, written only when `expectedRevision` is set, and it never is |
| `UnexpectedListeningSocket` | `drift-rules.yml` | `nixlab_drift_unexpected_listeners` (the script writes `nixlab_drift_unexpected_tcp_ports` and `_udp_ports`) |
| `FirewallRulesetChanged` | `drift-rules.yml` | `nixlab_drift_firewall_changed` |
| `ListeningTCPSocketsIncreased` | `prometheus-rules.yml`, `runtime-drift` | `nixlab_listening_tcp_sockets` |
| `NftablesRulesetDrift` | `prometheus-rules.yml`, `runtime-drift` | `nixlab_nftables_ruleset_sha256` |
| `DeploymentRevisionUnknown` | `prometheus-rules.yml`, `runtime-drift` | `nixlab_system_revision` |

- Impact: the runbook map and the audit page listed protection that did not exist.
- Fix: delete the rules, the `runtime-drift` group and their runbook rows. `CriticalServiceFailed` stays.

## F2. LOW: `expectedRevision` cannot work

- Evidence: the option holds a build-time string, and a configuration cannot contain its own commit, so
  no value is ever correct. The script also ran `eval "$revisionCommand"`, which executes a string from
  the configuration for no benefit.
- Fix: delete `expectedRevision`, `revisionCommand` and the revision block in the script. The two VM tests
  stop setting them, and `drift-detection` no longer asserts `nixlab_drift_revision_mismatch`.
- Not changed: `system.configurationRevision` in `flake.nix` stays. Comparing the running revision to the
  tip of `release` is a separate change.

## F3. INFO: Detection gap

- No alert now covers a dirty running revision, a growing set of listening sockets, or a changed nftables
  ruleset. None of them worked before, so detection did not get worse. KG-20 records this. The Grafana
  security-posture panels that read `nixlab_listening_tcp_sockets` and `nixlab_listening_udp_sockets`
  already show no data and are not touched.
- The drift script still writes `nixlab_drift_unexpected_tcp_ports` and `_udp_ports`. No rule reads them.

## Validation

- Both rule files parse as YAML. `prometheus-rules.yml` has 22 alerts (was 25) and `drift-rules.yml` has 1
  (was 4). `nix` was not available here; CI evaluates all hosts and runs the `drift-detection` and
  `deployment-freshness` VM tests.

## Rollback

Revert the PR. It deletes rules and an unused option, and no host sets the option.
