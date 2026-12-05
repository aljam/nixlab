# PostgreSQL

## Applies to

`PostgreSQLUnreachable`, `PostgreSQLTLSVerificationFailed`, `PostgreSQLCertificateExpiringSoon`, `PostgreSQLCertificateExpiringCritical`. PostgreSQL runs on `r820`.

## Check

Read-only, on `r820`:

```console
systemctl status postgresql
journalctl -u postgresql -n 100 --no-pager
ss -tlnp | grep 5432
sudo openssl x509 -in /var/lib/postgresql/tls/server.crt -noout -subject -enddate
```

From `r730xd`, test the client path with `sslmode=verify-full`.

## Respond

| Condition | Action |
|---|---|
| Service down | Fix the cause in the journal, then start the unit. Do not delete the data directory. |
| Reachable locally, not from clients | Check the firewall rule for the client address and the `hostssl` entry for that database and role. |
| TLS verification fails | Check the certificate chain, the hostname the client uses, and whether the certificate was replaced by a bootstrap self-signed one. |
| Certificate expiring | Renew in pfSense, then run `scripts/deploy-postgres-cert.sh` from an administrator workstation. It asks for the sudo password once. |

The deployed certificate is the authoritative one; the NixOS unit only creates a bootstrap certificate when none exists.

## Verify

An authenticated query succeeds from `r730xd` with `sslmode=verify-full`, Matrix and PeerTube can read their data, and the alert clears after the next scrape.

## Related

- [PostgreSQL restore drill](postgresql-restore-drill.md)
- [Recovery](../RECOVERY.md#restore-postgresql-and-reconnect-clients)
- [Alert runbook map](alert-runbook-map.md)
