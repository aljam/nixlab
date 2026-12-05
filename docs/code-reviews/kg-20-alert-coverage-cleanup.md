# KG-20: Alert coverage cleanup

## Scope

This change removes Prometheus alert rules that cannot fire because no fleet
exporter produces the metrics they query. It does not add new collectors or
change existing collector behavior.

## Removed rules

### `upstream-network-rules.yml`

Removed all four rules:

- `UpstreamDNSUnavailable`
- `UpstreamDNSLatencyHigh`
- `UpstreamDNSLatencyHigh`
- `DHCPServiceUnavailable`
- `DHCPLeasePoolExhaustion`

The DNS rules query `probe_success` and `probe_duration_seconds` for the
`blackbox-upstream-dns` job. The DHCP rules query `nixlab_dhcp_service_up`,
`nixlab_dhcp_leases_used`, and `nixlab_dhcp_leases_total`. No repository
module produces these metrics.

The file remains as a documented placeholder so future collectors have an
obvious place to reintroduce these checks.

### `drift-rules.yml`

Removed:

- `NixOSRevisionDrift` — queries `nixlab_drift_revision_mismatch`, which no
  collector emits; the design also cannot reliably contain a host's own
  expected revision.
- `UnexpectedListeningSocket` — queries `nixlab_drift_unexpected_listeners`,
  while the collector emits `nixlab_drift_unexpected_tcp_ports` and
  `nixlab_drift_unexpected_udp_ports`.
- `FirewallRulesetChanged` — queries `nixlab_drift_firewall_changed`, which no
  collector emits.

Retained:

- `CriticalServiceFailed` — queries
  `nixlab_drift_failed_critical_units`, which the drift collector produces.
  It remains conditional on hosts configuring `criticalUnits`.

## Retained rules

`deployment-freshness-rules.yml` is unchanged. Its
`nixlab_deployment_age_seconds` metric is produced by `r730xd`, which enables
`drift-monitoring`. The alerts will therefore remain quiet on hosts that do
not export the metric, but they are not dead rules.

## Risk

Low. This removes alert rules that cannot fire today. No service, collector,
scrape target, or notification route is changed.

## Verification

- Validate all remaining YAML rule files.
- Run the monitoring-coverage test.
- Confirm that no retained expression references a metric without a producer.
- Confirm that `CriticalServiceFailed` remains loaded and that hosts intended
  to use it configure `criticalUnits`.

## Follow-up

KG-20 also identifies coverage-limit issues beyond these dead rules. Those
should be addressed separately after the dead alerts are removed.
