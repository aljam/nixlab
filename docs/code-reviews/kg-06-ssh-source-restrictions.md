# KG-06: SSH source restrictions

## Finding

The SSH firewall rule for TCP/22 has no source restriction. Any host able to
route to a server can attempt key-based SSH authentication.

## Change

Add `modules.features.ssh.allowedSources`.

When the list is non-empty:

- Disable NixOS's broad SSH firewall opening with
  `services.openssh.openFirewall = false`.
- Add one nftables input rule per declared source for TCP/22.

Set the `server-core` role to allow SSH only from the declared LAN addresses
of `navi` and `oryx`:

- `networking.fleet.navi.lanIp`
- `networking.fleet.oryx.lanIp`

## Desktop behavior

Desktop hosts retain the existing unrestricted SSH firewall behavior. Their
iptables firewall backend ignores `extraInputRules`, so adding source
restrictions there would not provide the intended enforcement.

## Risk

Medium. This can lock out server administration if the desktop LAN addresses
change or if administration is performed from an undeclared source. The
addresses are sourced from the existing fleet configuration rather than
hard-coded.

## Verification

- `nix flake check`
- Build r730, r730xd, and r820
- Confirm SSH succeeds from `navi` and `oryx` LAN addresses
- Confirm SSH is rejected from an undeclared LAN source
- Confirm desktop SSH behavior is unchanged
