# Deployment freshness

## Applies to

`DeploymentStale` (active generation older than 7 days) and `DeploymentVeryStale` (older than 30 days). See also `NixOSRevisionDrift` and `DeploymentRevisionUnknown`.

## Check

Read-only, on the affected host:

```console
systemctl status nixos-upgrade.timer
journalctl -u nixos-upgrade.service -n 100 --no-pager
nixos-version --configuration-revision
```

Determine whether the timer is inactive, the service is failing, or the host was off.

## Respond

1. Service failing: fix the cause shown in the journal (build failure, network or cache access, flake lock fetch).
2. Timer inactive: confirm the configuration enables auto-upgrade and that the last deployment did not disable it.
3. Deploy manually from an administrator workstation with `nix run .#deploy -- <host>`. Deploy one host at a time and verify before the next.
4. If the revision is unknown or the deployment is dirty, do not redeploy yet. Follow [Host compromise recovery](host-compromise-recovery.md).

## Verify

The reported revision matches the intended commit, the alert clears after the next scrape, and `nixos-upgrade.timer` shows a next run time.

## Related

- [Deployment](../DEPLOYMENT.md)
- [Alert runbook map](alert-runbook-map.md)
