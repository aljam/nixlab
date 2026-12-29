# Runbooks

Step-by-step procedures, by situation. If an alert sent you here, look it up in the [alert map](alert-runbook-map.md). For symptoms without an alert, use [Troubleshooting](../TROUBLESHOOTING.md).

## Start here

- [Host down](host-down.md)
- [Incident severity and response expectations](incident-severity.md)
- [Alert runbook map](alert-runbook-map.md)

## Hosts and hardware

- [Disk health](disk-health.md)
- [Storage capacity](storage-capacity.md)
- [Nix store hygiene](nix-store-hygiene.md)
- [Watchdog and out-of-memory protection](reliability.md)
- [UPS (NUT)](ups.md)
- [Secure Boot with Lanzaboote](secure-boot.md)
- [LUKS migration runbook](luks-migration.md)

## Deploys and upgrades

- [Upgrade rollback](upgrade-rollback.md)
- [Deployment freshness](deployment-freshness.md)

## Network and public sites

- [Public endpoint](public-endpoint.md)
- [Upstream network](upstream-network.md)
- [Tailscale health](tailscale.md)
- [Loki Remote Access Firewall](loki-remote-access-firewall.md)

## Services

- [Single sign-on (Kanidm)](sso.md)
- [Forgejo (GitHub mirror on r820)](forgejo.md)
- [Paperless-ngx](paperless.md)
- [PostgreSQL](postgresql.md)
- [Monitoring outage response](monitoring-outage.md)

## Backup and recovery

- [Backup assurance](backup-assurance.md)
- [Restic restore drill](restic-restore-drill.md)
- [PostgreSQL restore drill](postgresql-restore-drill.md)
- [Service recovery and verification inventory](service-recovery-matrix.md)
- [Public-service recovery matrix](public-service-recovery-matrix.md)
- [Matrix recovery matrix](matrix-recovery-matrix.md)
- [Media-stack recovery matrix](media-stack-recovery.md)
- [Public-site and Homepage recovery](public-site-homepage-recovery.md)

## Security incidents and rotation

- [Host compromise recovery](host-compromise-recovery.md)
- [Cross-service SOPS secret compromise](sops-secret-compromise.md)
- [Incident evidence preservation standard](incident-evidence.md)
- [Incident-response tabletop exercise](incident-tabletop.md)
- [PeerTube PostgreSQL password lifecycle](peertube-postgresql-password.md)
- [Matrix reCAPTCHA key rotation](matrix-recaptcha-key-rotation.md)
