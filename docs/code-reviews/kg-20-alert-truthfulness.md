# KG-20: Alert truthfulness

## Scope

This change makes monitoring coverage tests reject alert configurations that
cannot fire. It does not add collectors, scrape targets, or new alerts.

## Changes

### Monitoring coverage test

`tests/monitoring-coverage.nix` now verifies that every Prometheus rule file
configured by a Prometheus-enabled host:

- Exists.
- Contains at least one `alert:` entry.

It also verifies that, when Prometheus alerts are loaded, at least one host has
`drift-monitoring` enabled with a nonempty `criticalUnits` list. Otherwise,
`CriticalServiceFailed` is loaded but cannot fire anywhere in the fleet.

### Empty upstream-network rules

The KG-20 cleanup left `upstream-network-rules.yml` as a comment-only
placeholder. This change removes it from `services.prometheus.ruleFiles`, so
Prometheus no longer loads a file with no alerts.

The placeholder file remains in the repository as documentation for the metrics
that a future DNS or DHCP collector would need to emit.

## Risk

Low. The changes strengthen evaluation-time checks and remove an empty rule
file from Prometheus. They do not change collectors, scrape targets, service
behavior, or notification routing.

## Verification

- `nix flake check`
- Run the monitoring-coverage test.
- Add a temporary unknown rule file or an alert-free rule file and confirm the
  test fails.
- Confirm `CriticalServiceFailed` has at least one host with `criticalUnits`
  configured.

## Follow-up

A later change can add an explicit `nixlab_*` metric allowlist so alert rules
cannot reference metrics that no collector emits.
