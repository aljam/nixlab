# Host baseline audit

## Status

Implemented.

## Controls

- Detect failed system systemd units.
- Measure persistent journal disk usage.
- Verify that audit records are recent and available.
- Verify SSH password authentication, interactive authentication, and direct root login remain disabled.
- Count recent privileged and identity-change audit events.
- Export baseline findings through node_exporter.
- Alert on failed units, excessive journal usage, stale audit records, and SSH hardening regressions.

## Validation

After a deploy, on a server host:

```console
sudo systemctl start nixlab-host-baseline.service
systemctl status nixlab-host-baseline.service
cat /var/lib/node-exporter/textfile/nixlab-host-baseline.prom
```

The unit is enabled on every host that imports `modules/roles/server-core.nix`
and repeats every 15 minutes. `tests/host-baseline.nix` is a NixOS VM test that
needs KVM. It is registered as the flake check `host-baseline`.

The audit is read-only and does not expose secret values or decrypted SOPS
contents.
