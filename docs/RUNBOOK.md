# Runbook

## Alert delivery test

> **Not available on any host on `main`.** `nixlab-alert-test` and
> `nixlab-alert-resolve` are installed only when
> `modules.features.alert-test.enable = true`, and no host sets it. Only the
> `alert-delivery` VM test enables it
> (`nix build -L .#checks.x86_64-linux.alert-delivery`).
>
> The helpers do not parse arguments. `--severity` is ignored. The severity is
> the build-time option `modules.features.alert-test.severity` (`info`,
> `warning` or `critical`, default `warning`), and they post to Alertmanager on
> `127.0.0.1:9093`, so they work only on the host that runs Alertmanager
> (`r730xd`). The commands below are the original text and describe the
> intended use if the module is enabled there. See
> [KG-20](KNOWN-GAPS.md#kg-20-alerts-that-cannot-fire).

Use the controlled test alerts to validate the Alertmanager-to-Ntfy delivery
path:

```console
nixlab-alert-test --severity warning
nixlab-alert-resolve --severity warning
```

For critical delivery validation:

```console
nixlab-alert-test --severity critical
nixlab-alert-resolve --severity critical
```

Test alerts use the `NixLabAlertDeliveryTest` alert name. Resolve every test
alert after validating delivery.

## System services

Check for failed services:

```console
systemctl --failed
systemctl --user --failed
```
