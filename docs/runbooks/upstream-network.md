# Upstream network

## Applies to

Multiple hosts or public endpoints failing together, name resolution failures, or loss of internet access.

## Check

The servers use the pfSense gateway as default gateway and as their only DNS server, with static addressing and IPv6 off.

Read-only, on an affected host:

```console
ip addr
ip route
resolvectl status
resolvectl query <name>
ping -c 3 <gateway-address>
```

Get the gateway address with `nix eval .#nixosConfigurations.<host>.config.networking.fleet.proxy.ip`.

## Respond

| Symptom | Likely cause |
|---|---|
| Cannot reach the gateway | Switch, cable, or interface problem; use the iDRAC console |
| Gateway reachable, names fail | DNS on the gateway; fix there, not on each host |
| Names resolve, internet unreachable | Upstream provider or gateway uplink |
| Only desktops affected | Tailscale or NAT path; see [Tailscale](tailscale.md) |

The gateway configuration is not in this repository, so fixes there are manual and should be recorded.

## Verify

The gateway answers, DNS resolves internal and external names, public endpoints respond, and Prometheus targets recover.

## Related

- [Host down](host-down.md)
- [Public endpoint](public-endpoint.md)
- [Monitoring outage](monitoring-outage.md)
