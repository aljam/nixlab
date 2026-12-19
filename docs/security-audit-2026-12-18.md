# Security audit — 2026-12-18

Repository: `aljam/nixlab` at `main` `e27796de`. Method: static reading of the
flake, host configurations, feature modules, tests, workflows and documentation.
No host was rebuilt or inspected; findings that need a runtime check are marked.
Encrypted secret material was never opened.

## Findings

### SEC-001 — LiveKit ICE/TCP 7881 is published on all addresses

- Severity: Medium (impact), Unverified (likelihood)
- Evidence: `modules/features/matrix-rtc.nix:195-199` publishes
  `"${hostIp}:7880:7880"`, `"7881:7881"` and the UDP media range. Only 7881 is
  published without a bind address. No NixOS firewall rule covers it, and
  Podman/netavark may bypass `networking.firewall`
  ([NETWORKING.md — Container ports](NETWORKING.md#container-ports),
  [KG-19](KNOWN-GAPS.md#kg-19-unproven-direct-exposure-of-livekit)).
- Attack vector: WebRTC TCP fallback. Reachability from the LAN and beyond is
  unverified (see KG-19 open questions).
- Fix: bind the port to the host service address, matching 7880:

  ```nix
  "${hostIp}:7881:7881"
  ```

  `tests/service-exposure.nix:131-145` does not constrain 7881's bind address,
  so the change does not trip the fleet check.
- PR: none (S effort; can be sent as a follow-up)
- Confidence: High that the code does this today; Medium that the exposure is
  unintended, since the module comment says the media plane is deliberately
  direct (7881/tcp and the UDP range). If direct exposure is intended, document
  it and close KG-19.

### SEC-002 — Loki listens without authentication over plain HTTP

- Severity: Medium, Certain
- Evidence: `modules/features/loki.nix:49` `auth_enabled = false`;
  `hosts/r730xd/configuration.nix:178-180` sets `listenAddress` to the fleet
  address. The firewall rule is already fleet-address scoped
  (`modules/features/loki.nix:11-17,107-111`, #1248).
- Note: [KG-18](KNOWN-GAPS.md#kg-18-loki-is-unauthenticated-and-plaintext)
  and [NETWORKING.md](NETWORKING.md#loki) still describe the rule as allowing
  "the whole LAN /24". That wording is stale; the rule now lists the fleet
  `ip`/`lanIp` addresses. The documentation should be corrected as part of the
  follow-up.
- Attack vector: any process on an allowed source address can read every host's
  journal and push forged log lines. Logs contain sshd, sudo and service output.
- Fix: no non-secret minimal fix exists. Authentication needs a shared secret
  (a new SOPS entry) or a reverse proxy with basic auth / mTLS in front of Loki.
- PR: none (needs an owner decision on the secret)
- Confidence: High

### SEC-003 — Immich password login stays enabled by default

- Severity: Medium (review), Possible
- Evidence: `modules/features/immich.nix:37` `autoRegister = true` and `:47`
  `passwordLogin.enabled = true`, both with comments saying they exist so the
  first admin can sign in and link the account to Kanidm.
- Attack vector: the public surface is `https://photos.<domain>` behind HAProxy.
  With password login on and OAuth auto-register, anyone who reaches the public
  endpoint can create an account. Whether that is acceptable depends on whether
  the admin account is ever removed and whether password login is ever turned
  off after linking.
- Fix: decide the end state. If Kanidm is the only intended identity provider,
  set `passwordLogin.enabled = false` once the admin account exists, or gate
  registration. If password login is meant to stay, document why.
- PR: none (owner decision)
- Confidence: Medium

### SEC-004 — qBittorrent swarm port 6881 is open to any source

- Severity: Low, Certain
- Evidence: `modules/features/servarr.nix:106-107` adds 6881/tcp and 6881/udp
  to `allowedTCPPorts`/`allowedUDPPorts`; assertions at `:228` and `:233`
  require 6881 to stay allowed.
- Attack vector: peer connectivity. Anyone who can reach the host can connect.
  Whether pfSense forwards 6881 from WAN is not in the repository.
- Fix: none needed in the repository. The exposure is intentional and asserted.
  Confirm on pfSense that 6881 is not port-forwarded from WAN, or narrow the
  firewall rule if qBittorrent does not need inbound from outside the LAN.
- PR: none
- Confidence: High

### SEC-005 — Matrix public registration behind CAPTCHA

- Severity: Low (intentional), Certain
- Evidence: `modules/features/matrix-synapse.nix:152-161` enables public
  registration with CAPTCHA and a conservative rate limit; the assertion at
  `:197` requires CAPTCHA whenever registration is enabled.
- Attack vector: automated account creation, mitigated by CAPTCHA and the rate
  limit.
- Fix: none. Documented as intentional.
- PR: none
- Confidence: High

## Checks that passed

- No `pull_request_target` in any of the 11 workflows.
- All action checkouts pinned to the same commit with
  `persist-credentials: false`.
- SSH is key-only, root login disabled, source-restricted (KG-22 resolved).
- The SOPS model asserts explicit `sopsFile`, `owner`, `group` and `mode` for
  every secret.
- The internal-only port list is asserted never to appear in
  `networking.proxyBackendPorts`.
- The forgejo-runner `IPAddressAllow`/`IPAddressDeny` precedence is correct:
  `IPAddressAllow` is evaluated before `IPAddressDeny`.

## Needs review

- `github_run_secret_scanning` is unavailable: GitHub Advanced Security is not
  enabled on the repository. The audit could not run the platform secret scan;
  it relied on the repository's own gitleaks workflow.
- KG-19 reachability: confirm with `ss -tlnp` on r730xd and a connection from
  another host whether 7881/tcp is reachable beyond the host.
- KG-18 documentation: correct the stale "LAN /24" wording in KNOWN-GAPS.md and
  NETWORKING.md now that the rule is fleet-scoped.

## Summary

| ID | Title | Severity | Fix |
|---|---|---|---|
| SEC-001 | LiveKit 7881 published on all addresses | Medium | One-line bind change |
| SEC-002 | Loki unauthenticated plaintext | Medium | Needs a secret decision |
| SEC-003 | Immich password login default | Medium | Owner decision |
| SEC-004 | qBittorrent 6881 open | Low | None, intentional |
| SEC-005 | Matrix public registration | Low | None, intentional |
