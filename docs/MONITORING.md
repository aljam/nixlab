# Monitoring

NixLab uses Prometheus, Grafana, Alertmanager, node_exporter, Loki, and drift
monitoring for fleet observability.

## Alert delivery

Controlled alert delivery tests validate that Alertmanager routes warning and
critical alerts to Ntfy and that recovery notifications are delivered.

See [`docs/audits/alert-delivery.md`](audits/alert-delivery.md).

> **Status on `main`.** The helper commands `nixlab-alert-test` and
> `nixlab-alert-resolve` come from `modules/features/alert-test.nix`, which no
> host enables. The `alert-delivery` VM test exercises the delivery path; the
> [Runbook](RUNBOOK.md#alert-delivery-test) explains the limits of the
> helpers. Several alert rules cannot fire in the current configuration
> ([KG-20](KNOWN-GAPS.md#kg-20-alerts-that-cannot-fire)). The authoritative
> description of what is monitored where is in [Modules](MODULES.md#observability-modules)
> and [Networking](NETWORKING.md#monitoring-traffic). The Prometheus rule names
> in this repository are listed by `grep -h 'alert:' modules/features/prometheus/rules/*.yml`.

## Components

- Prometheus collects metrics and evaluates alert rules.
- Alertmanager groups, repeats, and routes alerts.
- Ntfy delivers notifications.
- node_exporter exposes host metrics.
- The NUT exporter on r820 exposes the rack UPS (battery, load, status); see [UPS runbook](runbooks/ups.md).
- Loki collects logs.
- Drift monitoring detects configuration and service drift.
