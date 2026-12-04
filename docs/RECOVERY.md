# Recovery

## SOPS recovery

Before deploying a rebuilt or replaced host:

1. Generate a new age recipient for the host.
2. Update `.sops.yaml` with the new recipient.
3. Remove the retired host recipient.
4. Re-encrypt every secret authorized for that host ([Replace or rebuild a host](SECRETS.md#replace-or-rebuild-a-host), [Add a host recipient](SECRETS.md#add-a-host-recipient)).
5. Run the SOPS recovery drill. Both commands are keyless and never decrypt:

```console
nix build -L .#checks.x86_64-linux.sops-recovery
bash scripts/sops-recovery-drill.sh --all
```

   The earlier command `nix run .#vm -- --run sops-recovery` does not exist: the flake has no `vm` app. The check validates `.sops.yaml` and the files under `secrets/` as inputs and checks metadata only. To prove that a recipient can actually decrypt, run `bash scripts/sops-recovery-drill.sh --host <host> --decrypt` from a machine that holds an operator key. See [Recovery drill](SECRETS.md#recovery-drill).

6. Confirm the host can decrypt only its authorized secrets.
7. Deploy the host only after the drill passes.

For application data, see [Backups](BACKUPS.md#restoring-data). All Restic repositories are on the host they protect ([KG-04](KNOWN-GAPS.md#kg-04-all-restic-repositories-are-local-to-the-host-they-protect)).

## PostgreSQL recovery

After restoring PostgreSQL, reload the service:

```console
sudo systemctl reload postgresql
```

Verify from `r730xd` with `sslmode=verify-full`, then confirm that the
Prometheus TLS certificate-expiry alert clears.

## Post-recovery verification

Check Prometheus and Alertmanager for active or pending alerts. Important
signals include node-exporter targets, filesystem capacity, failed units,
memory pressure, PostgreSQL TCP reachability, and PostgreSQL TLS certificate
expiry.
