# Public service exposure

This document records the intended public exposure for services reachable through the pfSense HAProxy gateway.

| Public hostname | Service | Exposure | Security boundary | Disposition |
|---|---|---|---|---|
| `home.derezzed.info` | Homepage | `proxy` | Kanidm forward auth. | Keep public only while Kanidm remains required. |
| `jellyfin.derezzed.info` | Jellyfin | `proxy` | Application authentication. | Keep public only while user authentication and media-library permissions remain enforced. |
| `seerr.derezzed.info` | Overseerr | `proxy` | Application authentication. | Keep public only while request and administrative actions require authentication. |
| `sonarr.derezzed.info` | Sonarr | `proxy` | Kanidm forward auth; public probe may receive 200 or 401. | Keep public only while Kanidm remains required. |
| `radarr.derezzed.info` | Radarr | `proxy` | Kanidm forward auth; public probe may receive 200 or 401. | Keep public only while Kanidm remains required. |
| `prowlarr.derezzed.info` | Prowlarr | `proxy` | Kanidm forward auth; public probe may receive 200 or 401. | Keep public only while Kanidm remains required. |
| `bazarr.derezzed.info` | Bazarr | `proxy` | Kanidm forward auth. | Keep public only while Kanidm remains required. |
| `lidarr.derezzed.info` | Lidarr | `proxy` | Kanidm forward auth; public probe may receive 200 or 401. | Keep public only while Kanidm remains required. |
| `autobrr.derezzed.info` | Autobrr | `proxy` | Kanidm forward auth. | Keep public only while Kanidm remains required. |
| `grafana.derezzed.info` | Grafana | `proxy` | Application authentication. | Keep public only while administrative access remains authenticated. |
| `vault.derezzed.info` | Vaultwarden | `proxy` | Application authentication. | Keep public only while signups remain disabled and administrative access remains protected. |
| `matrix.derezzed.info` | Matrix Synapse | `proxy` | Application authentication; public registration requires CAPTCHA. | Keep public only while registration controls and administrative access remain enforced. |
| `rtc.derezzed.info` | Matrix RTC | `proxy` | JWT-protected Real-Time Communication service. | Keep public only while JWT validation and RTC access controls remain enforced. |
| `peertube.derezzed.info` | PeerTube | `proxy` | Application authentication. | Keep public only while signups remain disabled and administrative access remains protected. |
| `radio.derezzed.info` | Radio | `proxy` | Public streaming endpoint; administrative interface must remain internal. | Keep public only while the administrative interface remains internal. |
| `photos.derezzed.info` | Immich | `proxy` | Kanidm OIDC. | Keep public only while Kanidm remains the interactive login. |
| `search.derezzed.info` | SearXNG | `proxy` | Public metasearch; limiter may answer curl with 429. | Keep public only while the limiter and loopback bind remain in place. |
| `auth.derezzed.info` | Kanidm | `proxy` | Kanidm accounts. | Keep public only while admin accounts remain protected. |
| `git.derezzed.info` | Forgejo | `proxy` | Kanidm SSO; sign-in required to view. | Keep public only while registration stays off. |
| `qb.derezzed.info` | qBittorrent | `proxy` | Kanidm forward auth. | Keep public only while Kanidm remains required. |
| `miniflux.derezzed.info` | Miniflux | `proxy` | Kanidm forward auth. | Keep public only while Kanidm remains required. |
| `bookmarks.derezzed.info` | Linkding | `proxy` | Kanidm forward auth. | Keep public only while Kanidm remains required. |
| `status.derezzed.info` | Uptime Kuma | `proxy` | Kanidm forward auth. | Keep public only while Kanidm remains required. |
| `cleanuparr.derezzed.info` | Cleanuparr | `proxy` | Kanidm forward auth. | Keep public only while Kanidm remains required. |
| `urbit.derezzed.info` | Urbit | `proxy` | Own login. | Keep public only while the ship login remains required. |

## Rules

- Every public hostname must be intentionally declared in `docs/public-endpoints.json`.
- Public endpoints must use HTTPS and require HSTS.
- Public endpoints must require TLS 1.2 or newer.
- Administrative interfaces, databases, caches, message queues, and internal services must not be publicly reachable.
- Debug endpoints, metrics, source maps, and sensitive diagnostics must not be publicly exposed unless explicitly approved.
- Public exposure must be reviewed whenever a service, port, route, or authentication boundary changes.
