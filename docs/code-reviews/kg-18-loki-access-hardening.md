# KG-18: Loki access hardening

## Finding

Loki listened without authentication over HTTP, and its firewall rule allowed
the entire LAN `/24` to connect on TCP port 3100. Alloy ships each host's full
systemd journal, including `sshd`, `sudo`, and service output.

## Change

Replace the broad LAN rule with explicit per-host rules derived from
`networking.fleet`:

```nft
ip saddr <fleet-host-ip> tcp dport 3100 accept comment "Loki from <host>"
```

Add `services.nixlab.loki.allowedHosts`:

- An empty list permits every host declared in `networking.fleet`.
- A nonempty list permits only the named fleet hosts.
- Unknown host names fail evaluation.

This implements the first KG-18 recommendation: restrict the rule to the fleet
addresses at minimum.

## Deferred work

Loki remains unauthenticated and plaintext. TLS or authentication through a
reverse proxy, or mTLS, should be handled in a separate change after the
network exposure is narrowed.

## Risk

Low to medium. Alloy agents and Grafana clients must use an address present in
`networking.fleet`; otherwise they will lose Loki access. The default preserves
the current set of fleet hosts while removing access for every other LAN host.

## Verification

- `nix flake check`
- Build the Loki-enabled host configuration
- Confirm that the generated nftables rules contain one allow rule per allowed
  fleet IP and no `/24` rule
- Confirm that Alloy on each permitted host can still submit logs
- Confirm that an unlisted LAN host cannot connect to port 3100
