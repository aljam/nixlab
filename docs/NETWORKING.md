# Networking and exposure

This is the authoritative page for addresses, firewall rules, ports, reverse proxying, DNS, TLS, VPN and trust boundaries. Host pages link here instead of repeating the model. Per-host port tables are in [`hosts/`](hosts/); the security controls around them are in [Security](SECURITY.md).

This page describes the code on `main`. It cannot confirm what is running on a host. Anything set elsewhere (pfSense, DNS records, the Tailscale admin console) is marked as an open question.

## Contents

- [Address model](#address-model)
- [Trust zones](#trust-zones)
- [Firewall](#firewall)
- [Public services](#public-services)
- [Direct exposure exceptions](#direct-exposure-exceptions)
- [Loki](#loki)
- [Monitoring traffic](#monitoring-traffic)
- [VPN: Tailscale](#vpn-tailscale)
- [DNS](#dns)
- [TLS](#tls)
- [Risk register](#risk-register)
- [Diagnostic commands](#diagnostic-commands)

## Address model

No document in this repository should repeat an IP address. Addresses live in one place, `modules/features/networking-options.nix`, and every other file reads them.

| Option | Meaning |
|---|---|
| `networking.fleet.<host>.ip` | Static service address of the host. For the three servers this is the `eno1` address. For `navi` and `oryx` the `ip` field is distinct from `lanIp` and the module permits `100.` addresses, so the desktop `ip` is the Tailscale-reachable address. Open question: confirm in the Tailscale admin console |
| `networking.fleet.<host>.lanIp` | Static LAN address, for services that must work without Tailscale. Set for desktops only |
| `networking.fleet.proxy.ip` | The pfSense gateway. It is the default gateway, the only DNS server for the servers, and the HAProxy source address |
| `networking.fleet.nas.ip` | The NAS (`subnets.nas`). Not a NixOS host managed here |
| `networking.subnets` | Named prefixes: `lan`, `nas`, `management` |
| `networking.domains` | Named DNS domains. `primary` is `derezzed.info` and is also `networking.myDomain`. Six more domains are defined for service configuration |
| `networking.monitoringServer` | Host that runs Prometheus. Default `r730xd` |
| `networking.servicesBindAddress` | Address that proxied services bind to. Defaults to the host's `fleet.<host>.ip` |
| `networking.proxyBackendPorts` | TCP ports the HAProxy source address may reach. Feature modules append their own ports |
| `networking.internalOnlyPorts` | Read-only list, ports that must never appear in `proxyBackendPorts`: 5432, 9090, 9100, 9115, 9093, 3100, 3493, 9199, 2283, 8099, 8384, 28981, 8085, 9091, and the Kanidm-gated app ports |

Assertions in `networking-options.nix` enforce unique fleet addresses, addresses inside the allowed prefixes (`lan`, `nas`, `100.`), and that no internal-only port is proxied. To find an address, evaluate it rather than reading it from a document:

```bash
nix eval --raw .#nixosConfigurations.r730xd.config.networking.fleet.r730xd.ip
```

## Trust zones

| Zone | Members | What it can reach | Controls in the repository |
|---|---|---|---|
| WAN | Internet | HAProxy on pfSense only | None in the repository. pfSense configuration is not managed here |
| Proxy | pfSense (`fleet.proxy`) | `proxyBackendPorts` on each server; the NemoChonk inference server on `r730`; plaintext HTTP backends | nftables `ip saddr <proxy> tcp dport <port> accept`, one rule per port |
| Server LAN | `r730xd`, `r820`, `r730` | Each other only through explicit rules: PostgreSQL 5432 from `r730xd` to `r820`, node exporter scrapes, Loki pushes | Per-service `ip saddr` rules |
| Desktops | `navi`, `oryx` | Servers through SSH and the proxy; Tailscale peers | Host firewalls use iptables, not nftables ([desktop firewall](#desktop-firewall)) |
| VPN | Tailscale tailnet (desktops) | Whatever Tailscale ACLs permit | Not in the repository. Open question |
| Management | Authorised desktop, `deploy` user | SSH to servers | Key-only SSH, `AllowGroups` `wheel` and `deploy`, fail2ban |

The design assumption is that a server accepts traffic only from the proxy, from named peers on named ports, and SSH only from the home LAN and the Tailscale range. There is no east-west authentication on Loki, node exporter, Prometheus or Inkling beyond the source-address rule. Anyone who can spoof or take over an allowed source address reaches those services unauthenticated. Loki accepts only the fleet addresses in `modules/features/loki.nix`, not the whole LAN `/24`.

## Firewall

### Servers

Servers import `modules/roles/server-core.nix`, which sets `networking.nftables.enable = true`. The NixOS firewall stays enabled with its default drop policy, so each rule below is an allow rule in the `input-allow` chain of table `inet nixos-fw`.

| Rule | Source | Port | Defined in |
|---|---|---|---|
| SSH | `192.168.1.0/24` and `100.64.0.0/10` only (`openFirewall = false` plus a source rule; desktops also accept it on `tailscale0` through tailscaled) | 22/tcp | `modules/features/ssh.nix` |
| HAProxy backend | `networking.fleet.proxy.ip` | each of `proxyBackendPorts` | `modules/features/reverse-proxy-backends.nix` |
| Node exporter scrape | `fleet.<monitoringServer>.ip` | 9100/tcp | `reverse-proxy-backends.nix` |
| smartctl exporter scrape | `fleet.<monitoringServer>.ip` | its configured port | `reverse-proxy-backends.nix` |
| NUT exporter scrape (r820) | `fleet.<monitoringServer>.ip` | 9199/tcp | `reverse-proxy-backends.nix` |
| NUT upsd (r820) | one rule per entry of `modules.features.ups.clients` (`r730`, `r730xd`) | 3493/tcp | `modules/features/ups.nix` |
| PostgreSQL | one rule per unique `allowedClients` address | 5432/tcp | `modules/features/postgres.nix` |
| Loki | `networking.subnets.lan` as a /24 | 3100/tcp | `modules/features/loki.nix`, only when `services.nixlab.loki.listenAddress` is not loopback |
| NemoChonk | one rule per `allowedClients` entry | 8004/tcp | `modules/features/nemochonk-inference.nix` (Qwen4 on 8003 and Inkling on 8002 are disabled) |
| BitTorrent | `192.168.1.0/24` and `100.64.0.0/10` | 6881/tcp and 6881/udp | `modules/features/servarr.nix` |
| Minecraft | any | 25565/tcp | `modules/features/minecraft-neoforge.nix` |
| LiveKit media | any | 50100-50200/udp | `modules/features/matrix-rtc.nix` |

Other facts:

- IPv6 is disabled on servers (`networking.enableIPv6 = false`).
- NetworkManager is disabled on servers. `networking.useNetworkd` is not set, so the scripted network stack is in effect. Open question: confirm on a host with `networkctl status`.
- Servers use `networking.fleet.proxy.ip` as default gateway and as the only nameserver.
- `wireguard-tools` and `mkcert` are installed on servers. No WireGuard interface is configured anywhere in the repository.
- The assertion in `servarr.nix` requires 6881 to stay off `allowedTCPPorts` and `allowedUDPPorts`, and to keep a source-scoped input rule for the home LAN and Tailscale.

### Desktop firewall

`navi` and `oryx` use the default iptables firewall. `networking.nftables.enable` is not set on desktops, so `networking.firewall.extraInputRules` would have no effect there. Until merged [#931](https://github.com/aljam/nixlab/pull/931), `hosts/navi/configuration.nix`, `hosts/oryx/configuration.nix` and an import of `reverse-proxy-backends.nix` in `desktop-node.nix` carried such rules, which were inert ([KG-17](KNOWN-GAPS.md#kg-17-inert-desktop-nftables-rules)). They are gone. `tests/nftables-input-rules.nix` now fails a host that sets `extraInputRules` without the nftables backend.

Prometheus on `r730xd` scrapes the desktops' node exporter over `tailscale0`. `tailscaled` accepts traffic arriving on that interface itself, and port 9100 is not opened on any other interface, so no NixOS firewall rule is needed. The comment in `modules/roles/desktop-node.nix` records this. See [VPN: Tailscale](#vpn-tailscale).

Steam and Sunshine ports are open only to `networking.sshAllowedSources` (the home LAN and Tailscale), through source-restricted rules in `modules/features/gaming.nix`.

### Container ports

Podman is enabled on servers with `dockerCompat = false` and the Docker socket disabled. Ports published by `virtualisation.oci-containers` (LiveKit, lk-jwt-service) are added by Podman's own network rules, not by `networking.firewall`. Whether the `input-allow` chain also filters a published port such as 7881/tcp depends on how netavark installs its DNAT and forward rules. Open question: list the ruleset on `r730xd` (see [Diagnostic commands](#diagnostic-commands)) and compare it with the intended exposure in [Direct exposure exceptions](#direct-exposure-exceptions).

## Public services

Public hostnames are served to the internet by HAProxy on pfSense. The inventory and its test input is `docs/public-endpoints.json`. It is the single source for the edge-security workflow and for the Prometheus `blackbox-public` job, so adding a public hostname is a one-file change.

| Name | URL | Backend host | Expected status in inventory | Authentication ([`AUTHENTICATION.md`](AUTHENTICATION.md)) |
|---|---|---|---|---|
| `homepage` | `https://home.derezzed.info` | r730xd | 200 | Kanidm forward auth |
| `jellyfin` | `https://jellyfin.derezzed.info` | r730xd | 200 | Local accounts, registration disabled |
| `seerr` | `https://seerr.derezzed.info` | r730xd | 200 | Local accounts |
| `sonarr` | `https://sonarr.derezzed.info` | r730xd | 200 or 401 | Kanidm forward auth |
| `radarr` | `https://radarr.derezzed.info` | r730xd | 200 or 401 | Kanidm forward auth |
| `prowlarr` | `https://prowlarr.derezzed.info` | r730xd | 200 or 401 | Kanidm forward auth |
| `bazarr` | `https://bazarr.derezzed.info` | r730xd | 200 | Kanidm forward auth |
| `lidarr` | `https://lidarr.derezzed.info` | r730xd | 200 or 401 | Kanidm forward auth |
| `autobrr` | `https://autobrr.derezzed.info` | r730xd | 200 | Kanidm forward auth |
| `grafana` | `https://grafana.derezzed.info` | r730xd | 200 | Local accounts, authenticator-app MFA |
| `vaultwarden` | `https://vault.derezzed.info` | r730xd | 200 | Local accounts, admin token, authenticator-app MFA |
| `matrix` | `https://matrix.derezzed.info` | r730xd | 200 | Local accounts, registration with CAPTCHA |
| `matrix-rtc` | `https://rtc.derezzed.info` | r730xd | 200 | JWT |
| `peertube` | `https://peertube.derezzed.info` | r730xd | 200 | Local accounts |
| `radio` | `https://radio.derezzed.info` | r730xd | 200 or 302 | None |
| `photos` | `https://photos.derezzed.info` | r730xd | 200 | Kanidm OIDC |
| `search` | `https://search.derezzed.info` | r730xd | 200 or 429 | None; SearXNG limiter may answer curl with 429 |
| `auth` | `https://auth.derezzed.info` | r820 | 200 | Kanidm accounts |
| `git` | `https://git.derezzed.info` | r820 | 200 | Kanidm SSO; sign-in required to view |
| `paperless` | `https://paperless.derezzed.info` | r730xd | 200 | Kanidm forward auth |
| `qbittorrent` | `https://qb.derezzed.info` | r730xd | 200 | Kanidm forward auth |
| `miniflux` | `https://miniflux.derezzed.info` | r730xd | 200 | Kanidm forward auth |
| `bookmarks` | `https://bookmarks.derezzed.info` | r730xd | 200 | Kanidm forward auth |
| `status` | `https://status.derezzed.info` | r730xd | 200 | Kanidm forward auth |
| `cleanuparr` | `https://cleanuparr.derezzed.info` | r730xd | 200 | Kanidm forward auth |
| `urbit` | `https://urbit.derezzed.info` | r730xd | 200 or 405 | Own login. The edge HEAD check follows the login redirect and currently lands on 405; a GET of the login page returns 200 |
| `derezzed` | `https://derezzed.info` | r730xd | 200 | None |
| `stickers` | `https://stickers.derezzed.info/index.json` | r730xd | 200 | None |

Every inventory entry requires HSTS and a minimum TLS version of 1.2 in the edge-security workflow. The static site `derezzed.info` is probed at the apex URL. `stickers.derezzed.info` is probed at `/index.json`, because `/` returns nginx 403 when no index document is present. Public blackbox probes accept the `expected_status` values from the inventory. The Matrix client, federation, and RTC probes still use `http_2xx` and accept only 200.

How the pieces fit:

1. HAProxy on pfSense terminates TLS for each hostname and forwards to `<backend ip>:<port>`. The HAProxy configuration, certificates and ACME or renewal setup live on pfSense and are not in this repository ([`PUBLIC_SERVICES.md`](PUBLIC_SERVICES.md) states the requirements it must meet).
2. Each backend port is opened to the proxy address only, through `networking.proxyBackendPorts` and `reverse-proxy-backends.nix`.
3. Assertions in `modules/features/security-policy.nix` and `networking-options.nix` fail the build if an internal-only port is added to the list. The list is PostgreSQL, Prometheus, node exporter, Blackbox, Alertmanager, Loki, NUT, the NUT exporter, Immich, SearXNG, the Syncthing GUI, and every Kanidm-gated app port. HAProxy reaches those apps only through nginx on `8090`.
4. Prometheus probes every public URL with the blackbox exporter and `PublicEndpointDown` fires when `probe_success` is 0 for five minutes.

Things to know:

- Public blackbox probes accept each inventory entry's `expected_status`. Matrix client, federation, and RTC probes still use `http_2xx` and accept only 200.
- Homepage is behind Kanidm forward auth. It listens on loopback, and nginx on port 8090 checks the sign-in first ([`AUTHENTICATION.md`](AUTHENTICATION.md)).
- Backend traffic from HAProxy to the servers is plain HTTP on the LAN unless pfSense is configured otherwise. Open question: confirm whether any backend uses TLS.
- Matrix RTC is split. `rtc.derezzed.info` goes through the proxy to LiveKit on 7880 and lk-jwt-service on 8081, but the media plane (7881/tcp, 50100-50200/udp) is direct, see below.

## Direct exposure exceptions

These ports are reachable by sources other than the proxy or a single named peer. They are the places to look first when reviewing exposure.

| Port | Host | Service | Reachable from | Why it exists | Assessment |
|---|---|---|---|---|---|
| 22/tcp | all servers, desktops | SSH | `192.168.1.0/24` and `100.64.0.0/10` (desktops: also `tailscale0`) | Management | Key-only, `PermitRootLogin = "no"`, `AllowGroups` limited, fail2ban, source-restricted firewall rule. See [Risk register](#risk-register) |
| 22000/tcp+udp, 21027/udp | `navi`, `oryx`, `r730xd` | Syncthing | `networking.sshAllowedSources` | File sync | GUI stays on loopback. [`syncthing.md`](syncthing.md) |
| 6881/tcp, 6881/udp | `r730xd` | qBittorrent | `192.168.1.0/24` and `100.64.0.0/10` | Peer connectivity for torrents | Source-restricted in `servarr.nix`. Internet peers can still be reached outbound. Whether pfSense forwards this port from WAN is not in the repository |
| 25565/tcp | `r730xd` | NeoForge Minecraft | Any source | Game clients | Intentional. `modules.features.minecraft-neoforge.openFirewall = true`. UDP 25565 stays closed unless query is enabled. Whether pfSense forwards this port from WAN is not in the repository |
| 50100-50200/udp | `r730xd` | LiveKit media | Any source | WebRTC media | Needed for calls. `use_external_ip = true` |
| 7881/tcp | `r730xd` | LiveKit ICE/TCP | Published by Podman on all addresses; no NixOS rule | WebRTC TCP fallback | Open question: see [Container ports](#container-ports) |
| 27015, 27036, 27037, 27040 (tcp and udp) | desktops | Steam | `networking.sshAllowedSources` | Remote play, local game transfers | Not reachable from other networks |
| 3100/tcp | `r730xd` | Loki | Fleet host addresses and the proxy | Log ingestion from every host | Unauthenticated. See [Loki](#loki) |
| 5432/tcp | `r820` | PostgreSQL | `r730xd` address only | Application databases | `hostssl` with `scram-sha-256` is asserted in the module. See [`hosts/r820.md`](hosts/r820.md#postgresql) |
| 8004/tcp | `r730` | NemoChonk (Qwen4 on 8003 and Inkling on 8002 are disabled) | One address per `allowedClients` entry | LLM inference for desktops | Plain HTTP with an API key. The allowed client is the pfSense address because desktops route through it |
| 3493/tcp | `r820` | NUT upsd | `r730` and `r730xd` addresses only; upsd also listens on loopback | UPS state and shutdown signal for the secondaries | Authenticated for control, unauthenticated for reads. See [`runbooks/ups.md`](runbooks/ups.md) |
| 9199/tcp | `r820` | NUT exporter | `fleet.<monitoringServer>.ip` only | UPS metrics | Plain HTTP, unauthenticated |
| 9100/tcp | all servers | node exporter | `fleet.<monitoringServer>.ip` only | Metrics | Plain HTTP, unauthenticated |

Desktop port 9100 is a special case: it is not in `allowedTCPPorts`, so only Tailscale's own `ts-input` rule makes it reachable over `tailscale0` ([`hosts/navi.md`](hosts/navi.md#network-exposure)).

## Loki

Loki (`modules/features/loki.nix`, namespace `services.nixlab.loki`) is the only service that every host talks to. The facts:

| Item | Value |
|---|---|
| Enabled on | `r730xd` (`services.nixlab.loki.enable`) |
| Listen address | `services.nixlab.loki.listenAddress`, set on `r730xd` to the host's fleet address. The module default is loopback |
| HTTP port | 3100 |
| gRPC port | 9096, loopback only |
| Authentication | `auth_enabled = true` with tenant `nixlab` (`X-Scope-OrgID`). This is a tenant header, not cryptographic authentication. Access control remains the r730xd bind address and the fleet-source firewall rule |
| Transport | Plain HTTP |
| Retention | `720h`, from `services.nixlab.loki.retentionPeriod` |
| Rejected samples | Older than 168 hours (`reject_old_samples_max_age`) |
| Firewall | `ip saddr { <log shippers and proxy> } tcp dport 3100 accept`, added only when `listenAddress` is not loopback. The NAS address is not included |
| Clients | Grafana Alloy on every host (`services.nixlab.logShipping`, enabled by `modules/roles/common.nix` with `mkDefault`) and Grafana on `r730xd` (`services.nixlab.grafana.lokiUrl`) |
| Plaintext allow-list | `services.nixlab.logShipping.allowedLokiHosts`, defaulting to the monitoring server. An assertion rejects any other plaintext, non-loopback endpoint |

Alloy ships the whole systemd journal, so sshd, sudo and service logs from every host leave the host in clear text. Loki requires the `nixlab` tenant header, but that header is not a secret. The host firewall allows the five NixOS hosts, their desktop LAN addresses, and the proxy. The NAS is excluded. A permitted source can still push forged log lines or query journals. Cryptographic authentication or TLS would need a reverse proxy or new secrets and is tracked as [KG-18](KNOWN-GAPS.md#kg-18-loki-is-unauthenticated-and-plaintext).

Open question: how desktop journals reach `r730xd`. The rule allows each desktop Tailscale address, each desktop LAN address, and the proxy. The path those packets take is not shown in the repository. Check with the `{host="navi"}` query in Grafana Explore.

Runbook: [`runbooks/loki-remote-access-firewall.md`](runbooks/loki-remote-access-firewall.md). Merged [#915](https://github.com/aljam/nixlab/pull/915) added the `loki-firewall-rule` evaluation check, which requires every TCP/3100 rule to name LAN sources no wider than a /24 and forbids opening 3100 through `allowedTCPPorts` or port 9096 at all. Merged [#938](https://github.com/aljam/nixlab/pull/938) removed the unregistered `loki-firewall` test it replaces.

## Monitoring traffic

| Flow | Direction | Port | Notes |
|---|---|---|---|
| Prometheus to server node exporters | `r730xd` to each server | 9100 | Allowed by `reverse-proxy-backends.nix` |
| Prometheus to desktop node exporters | `r730xd` to desktops | 9100 | `r730xd` has no Tailscale client. It reaches desktops through the pfSense Tailscale subnet router, which must NAT outbound traffic ([`monitoring-tailscale-nat.md`](monitoring-tailscale-nat.md)) |
| Prometheus to blackbox exporter | loopback | 9115 | Internal-only, asserted never proxied |
| Prometheus to public endpoints | `r730xd` to HAProxy | 443 | Probes every entry in `docs/public-endpoints.json` |
| Prometheus to PostgreSQL | `r730xd` to `r820` | 5432 | TCP probe, plus a TLS probe when a CA file is configured |
| Prometheus to HAProxy stats | `r730xd` to pfSense | 8404 | Static scrape target defined in `hosts/r730xd/configuration.nix` as a literal address and port |
| Alertmanager to ntfy relay | loopback | 9095 | The relay listens on `127.0.0.1` and `prometheus-alerts.nix` asserts it is never proxied. The ntfy URL is the `ntfy-url` secret |
| Alloy to Loki | every host to `r730xd` | 3100 | See [Loki](#loki) |

`docs/monitoring-tailscale-nat.md` contains private and Tailscale addresses. See [KG-21](KNOWN-GAPS.md#kg-21-private-addresses-in-documentation).

## VPN: Tailscale

Tailscale is configured on the desktops (`navi`, `oryx`) in `modules/roles/desktop-node.nix` (`services.tailscale`), with `useRoutingFeatures = "both"` and `--accept-routes`. `both` enables IP forwarding and allows the node to be a subnet router or exit node when routes are advertised. The repository does not advertise any route. Whether the admin console advertises or approves one is an open question.

- The servers do not run Tailscale. `r730xd` reaches desktops through the pfSense subnet router.
- `modules/features/tailscale-health.nix` exports health metrics. `desktop-node.nix` enables it on both desktops. Its VM test is `tailscale-health` and its runbook is [`runbooks/tailscale.md`](runbooks/tailscale.md).
- ACLs, tags, key expiry and exit-node approvals are not in the repository. See [KG-23](KNOWN-GAPS.md#kg-23-tailscale-policy-is-undocumented).
- There is no WireGuard configuration. Older notes that mention WireGuard do not describe repository state.

## DNS

- Servers use only `networking.fleet.proxy.ip` as nameserver. `r730xd` also sets `services.resolved.enable = true`.
- Public records for `derezzed.info` and the other named domains live outside the repository (registrar or DNS provider). The repository cannot show what they point to.
- Internal name resolution, split-horizon behaviour and DHCP reservations are pfSense configuration. The earlier statement that DHCP static leases provide server addresses is not supported: servers set static addresses on `eno1` in `server-core.nix`.
- The Prometheus alerts `UpstreamDNSUnavailable`, `UpstreamDNSLatencyHigh`, `DHCPServiceUnavailable` and `DHCPLeasePoolExhaustion` depend on metrics that nothing in the repository produces, so they cannot fire on `main` ([KG-20](KNOWN-GAPS.md#kg-20-alerts-that-cannot-fire)).
- `lk-jwt-service` is started with `--add-host=matrix.derezzed.info:<proxy>`, so that container resolves the Matrix hostname to the proxy rather than via DNS.

## TLS

| Hop | TLS | Managed by |
|---|---|---|
| Client to HAProxy | Yes, TLS 1.2 or newer, HSTS required | pfSense. Verified from outside by `edge-security.yml` |
| HAProxy to backends | Not shown. Backends listen on plain HTTP ports | pfSense. Open question |
| Matrix Synapse to PostgreSQL | Yes, `verify-full` against the pfSense root CA | `matrix-synapse.nix`, `pfsense-root-ca.nix`, `postgres.nix` |
| PeerTube to PostgreSQL | `database.ssl = true`. Certificate verification is not asserted. See [`hosts/r820.md`](hosts/r820.md#tls-certificate) | `peertube.nix`, `postgres.nix` |
| PostgreSQL server certificate | Local certificate, rotated by `postgresql-tls-cert.timer` on the first of each month at 03:00 with up to 30 minutes of delay | `postgres.nix` |
| Alloy to Loki | No | Plain HTTP, allow-listed by assertion |
| Prometheus to node exporters | No | Plain HTTP |
| Clients to the inference server | No | Plain HTTP plus API key |

Certificate expiry is watched by `PublicCertificateExpiringSoon` (less than 14 days), `PublicCertificateExpiringCritical` (less than 7 days), `PostgreSQLCertificateExpiringSoon` and `PostgreSQLCertificateExpiringCritical`.

## Risk register

Facts first, then the concern. None of these are changed by this documentation set. Ranking and ownership are in [Known gaps](KNOWN-GAPS.md).

| Risk | Evidence | Impact | Reference |
|---|---|---|---|
| SSH is limited to `192.168.1.0/24` and `100.64.0.0/10` | `openFirewall = false` plus source-restricted rules; deploy key `from=` | Key-only auth, `MaxAuthTries = 3` and fail2ban still apply. On desktops, tailscaled also accepts SSH on `tailscale0` | [KG-22](KNOWN-GAPS.md#kg-22-ssh-reachable-from-any-source) |
| Loki is plaintext and has no real authentication | [Loki](#loki) | Log forgery and read access to every host's journal from any fleet host | [KG-18](KNOWN-GAPS.md#kg-18-loki-is-unauthenticated-and-plaintext) |
| Homepage is behind Kanidm forward auth (resolved) | `modules/features/sso-forward-auth.nix` | Was: disclosed the service inventory and links | [KG-24](KNOWN-GAPS.md#kg-24-public-homepage-without-authentication) |
| Pinned container digests need manual bumps | `matrix-rtc.nix` | Security fixes in the images arrive only when the digest is bumped | [KG-25](KNOWN-GAPS.md#kg-25-mutable-container-image-tags) |
| LiveKit 7881/tcp published on all addresses | `matrix-rtc.nix` | Unclear filtering ([Container ports](#container-ports)) | [KG-19](KNOWN-GAPS.md#kg-19-unproven-direct-exposure-of-livekit) |
| Desktop `extraInputRules` were inert (resolved) | [Desktop firewall](#desktop-firewall) | Resolved by merged #931. A guard in `nftables-input-rules` prevents a repeat | [KG-17](KNOWN-GAPS.md#kg-17-inert-desktop-nftables-rules) |
| Unreachable alerts for DNS and DHCP | [DNS](#dns) | A DNS or DHCP outage raises no alert | [KG-20](KNOWN-GAPS.md#kg-20-alerts-that-cannot-fire) |
| Public blackbox probes accept each inventory status (resolved) | [Public services](#public-services) | Was: an endpoint that answered 401 would alert permanently | [KG-36](KNOWN-GAPS.md#kg-36-blackbox-probes-accept-only-http-200) |
| Private addresses in a document | `docs/monitoring-tailscale-nat.md` | Information disclosure in a public repository | [KG-21](KNOWN-GAPS.md#kg-21-private-addresses-in-documentation) |
| Whole-fleet root through GitHub | Auto-upgrade pulls `github:Aljam/nixlab` | A compromised repository or account reaches every server | [Security](SECURITY.md#automatic-upgrades) |

## Diagnostic commands

All commands are read-only. Run them on the host that owns the service.

```bash
# What is listening, and on which address?
ss -tlnp
ss -ulnp

# The active nftables rules, servers only
sudo nft list chain inet nixos-fw input-allow
sudo nft list ruleset | less

# A single rule by comment
sudo nft list chain inet nixos-fw input-allow | grep -i 'haproxy\|loki\|prometheus'

# Desktops use iptables, not nftables
sudo iptables -S nixos-fw

# Routing and DNS
ip -4 route
ip -br address
resolvectl status
getent hosts matrix.derezzed.info

# Reach a backend as the proxy would (run from the proxy or a host with the same source rule)
curl -sS -o /dev/null -w '%{http_code}\n' http://<backend-ip>:<port>/

# Public view from outside
curl -sSI https://grafana.derezzed.info | head -n 20

# Tailscale (desktops)
tailscale status
tailscale netcheck
```

Evaluating the expected values from the flake, without touching the host:

```bash
nix eval .#nixosConfigurations.r730xd.config.networking.proxyBackendPorts
nix eval .#nixosConfigurations.r730xd.config.networking.firewall.extraInputRules
```

The service-by-service troubleshooting matrix, including proxy and TLS failures, is in [Troubleshooting](TROUBLESHOOTING.md).
