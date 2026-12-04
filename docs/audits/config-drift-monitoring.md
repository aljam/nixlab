# Configuration drift monitoring

## Status

Partly implemented. Revision, listener and firewall alerts were removed because nothing produced their metrics ([KG-20](../KNOWN-GAPS.md#kg-20-alerts-that-cannot-fire)).

## Controls

- Detect failed critical systemd units.
- Export whether declared TCP and UDP ports are listening.
- Export deployment age and generation.
- Export drift findings through node_exporter.
- Alert on failed critical services and stale deployments.

## Validation

Run:

```console
nix flake check --show-trace
nix build .#checks.x86_64-linux.drift-detection
./result/bin/nixos-test-driver
```

Confirm that the VM test detects a failed critical service.
