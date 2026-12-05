# Fleet maintenance

Run these checks regularly. They complement CI, security assertions, Prometheus alerts, and the recovery runbook. This page is the schedule only: each task links to the page that owns its procedure.

## Routine cadence

| Frequency | Task | Procedure |
|---|---|---|
| Weekly | Review Prometheus and Alertmanager alerts. | [Alert runbook map](runbooks/alert-runbook-map.md) |
| Weekly | Check failed systemd units. | [System services](RUNBOOK.md#system-services) |
| Weekly | Check filesystem usage with `df -h` and the capacity trend. | [Storage capacity](runbooks/storage-capacity.md) |
| Monthly | Review and merge the `updates` workflow PR after validation. | [Updates](UPDATES.md#review-a-lock-file-update) |
| Monthly | Run **Actions -> CI -> Run workflow** on `main` to build all hosts and upload closures to Cachix. | [Testing and CI](TESTING-AND-CI.md#github-workflows) |
| Quarterly | Complete the SOPS recipient audit. | [Secrets](SECRETS.md#recipient-audit) |
| Quarterly | Complete the security review checklist. | [Security review](SECURITY-REVIEW.md) |
| Quarterly | Review architecture, networking, secrets, update, and recovery docs. | [Documentation index](README.md) |

## Certificate expiry

PostgreSQL certificate-expiry alerts warn at 14 days and become critical at 7 days. The public-certificate alerts use the same thresholds ([Networking](NETWORKING.md)).

## Keep documentation current

Update the document that owns an affected topic in the same PR. See the [documentation index](README.md).
