# Host down

## Applies to

`NodeDown` for a server or desktop.

## Check

Separate a host outage from a monitoring outage first:

1. Check another host's `NodeDown` state. If several hosts are down at once, suspect the network or Prometheus; follow [Monitoring outage](monitoring-outage.md).
2. Ping the host and try SSH from an authorized desktop. Server SSH accepts only the declared source addresses once source restrictions are deployed.
3. For servers, open the iDRAC console to see whether the host is powered, hung, or stuck at boot.
4. For a desktop, `NodeDown` can be a Tailscale or NAT path problem rather than an outage; see [Tailscale](tailscale.md).

## Respond

- Host reachable but node-exporter down: check `systemctl status prometheus-node-exporter` and the firewall.
- Host hung or at a boot error: capture the console output, then boot a previous generation from the boot menu.
- Disk or pool errors at boot: stop, and follow [Recovery](../RECOVERY.md#before-touching-disks). Do not format anything.
- Unexplained reboot or unknown revision: follow [Host compromise recovery](host-compromise-recovery.md).

## Verify

SSH works, node-exporter is up, Prometheus shows the target healthy, and the host's services pass their own checks.

## Related

- [Service recovery matrix](service-recovery-matrix.md)
- [Alert runbook map](alert-runbook-map.md)
