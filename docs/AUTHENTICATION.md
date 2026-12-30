# Authentication

This document inventories authentication boundaries for services exposed through the public gateway.

The Port column is the backend port on `r730xd` that the gateway forwards to (`networking.proxyBackendPorts` in the service modules). Homepage is 8082 (`modules/features/homepage.nix`) and Autobrr is 7474 (`modules/features/autobrr.nix`); earlier revisions of this table listed 8080 and 9696. The authentication columns and review dates are an operational record that the repository cannot verify. Gateway behaviour, the full public inventory and the exposure risks are in [Networking](NETWORKING.md#public-services). Homepage and the *arr apps are behind Kanidm forward auth ([SSO runbook](runbooks/sso.md)).

| Public hostname | Service | Port | Authentication | Administrative access | Self-registration | MFA | API keys | Last reviewed |
|---|---|---:|---|---|---|---|---|---|
| `home.derezzed.info` | Homepage | 8082 (through the forward-auth nginx on 8090) | Kanidm forward auth (`arr_users`) | None | N/A | N/A | None | 2026-11-01 |
| `jellyfin.derezzed.info` | Jellyfin | 8096 | Local accounts | Dedicated administrator account | Disabled | Not supported | Five expected integration keys | 2026-11-01 |
| `seerr.derezzed.info` | Jellyseerr/Overseerr | 5055 | Local accounts | Dedicated administrator account | Admin-controlled | Not supported | None | 2026-11-01 |
| `radarr.derezzed.info` | Radarr | 7878 | Kanidm forward auth; the app's own login is off behind it | Public, authenticated | N/A | Not supported | Protected | 2026-11-01 |
| `sonarr.derezzed.info` | Sonarr | 8989 | Kanidm forward auth; the app's own login is off behind it | Public, authenticated | N/A | Not supported | Protected | 2026-11-01 |
| `lidarr.derezzed.info` | Lidarr | 8686 | Kanidm forward auth; the app's own login is off behind it | Public, authenticated | N/A | Not supported | Protected | 2026-11-01 |
| `prowlarr.derezzed.info` | Prowlarr | 9696 | Kanidm forward auth; the app's own login is off behind it | Public, authenticated | N/A | Not supported | Protected | 2026-11-01 |
| `bazarr.derezzed.info` | Bazarr | 6767 | Kanidm forward auth; the app's own login is off behind it | Public, authenticated | N/A | Not supported | Protected | 2026-11-01 |
| `autobrr.derezzed.info` | Autobrr | 7474 | Kanidm forward auth (forwarded username) | Public, authenticated | N/A | Not supported | Protected | 2026-11-01 |
| `qb.derezzed.info` | qBittorrent | 8080 (through the forward-auth nginx on 8090) | Kanidm forward auth; qBittorrent's own login is skipped for localhost | Public, authenticated | N/A | Not supported | Protected | 2026-12-14 |
| `auth.derezzed.info` | Kanidm (on r820) | 8443 | Kanidm accounts | `admin` and `idm_admin` | Disabled | Passkey or TOTP | OAuth2 client secrets | 2026-12-14 |
| `grafana.derezzed.info` | Grafana | 3000 | Kanidm SSO, local accounts as fallback | Dedicated administrator account | Disabled | Authenticator app | Service-account tokens | 2026-11-01 |
| `git.derezzed.info` | Forgejo | 3000 | Kanidm SSO only (internal password sign-in disabled) | Dedicated administrator account | Disabled | Not supported | None | 2026-12-13 |
| `vault.derezzed.info` | Vaultwarden | 8222 | Local accounts | Admin token required | Disabled | Authenticator app | None | 2026-11-01 |
| `matrix.derezzed.info` | Matrix Synapse | 8008 | Local accounts | Dedicated administrator account | Enabled with CAPTCHA | Not supported | None | 2026-11-01 |
| `rtc.derezzed.info` | Matrix RTC | 443 | JWT | Administrative API not public | N/A | N/A | JWT | 2026-11-01 |
| `peertube.derezzed.info` | PeerTube | 9000 | Local accounts | Dedicated administrator account | Disabled | Not supported | None | 2026-11-01 |
| `radio.derezzed.info` | Radio | 8000 | None | Administrative interface not public | N/A | N/A | None | 2026-11-01 |
| `photos.derezzed.info` | Immich | 2283 (through nginx on 80) | Kanidm OIDC | Dedicated administrator account | Disabled | Kanidm MFA | Session / API keys | 2026-12-23 |
| `search.derezzed.info` | SearXNG | 8099 (through nginx on 80) | None | Not public | N/A | N/A | None | 2026-12-23 |
| `miniflux.derezzed.info` | Miniflux | 8085 (through the forward-auth nginx on 8090) | Kanidm forward auth | Public, authenticated | N/A | N/A | None | 2026-12-30 |
| `bookmarks.derezzed.info` | Linkding | 9091 (through the forward-auth nginx on 8090) | Kanidm forward auth | Public, authenticated | N/A | N/A | None | 2026-12-30 |
| `status.derezzed.info` | Uptime Kuma | 3001 (through the forward-auth nginx on 8090) | Kanidm forward auth | Public, authenticated | N/A | N/A | None | 2026-12-30 |
| `cleanuparr.derezzed.info` | Cleanuparr | 11011 (through the forward-auth nginx on 8090) | Kanidm forward auth | Public, authenticated | N/A | N/A | None | 2026-12-30 |
| `urbit.derezzed.info` | Urbit | 8181 | Own login | Own login | N/A | N/A | None | 2026-12-30 |

## Rules

- Public administrative interfaces must require authentication.
- Public self-registration must be explicitly approved and rate-limited.
- API keys must be stored in SOPS-managed secrets, not committed in plaintext.
- Services must not expose internal addresses, stack traces, or sensitive diagnostics.
- Authentication boundaries must be reviewed when services, ports, or public exposure change.
