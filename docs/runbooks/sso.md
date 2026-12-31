# Single sign-on (Kanidm)

Kanidm on r820 is the OIDC provider for the homelab. It covers Grafana and Forgejo natively, Homepage and the *arr apps through oauth2-proxy ([forward auth](#homepage-and-the-arr-apps-forward-auth)), and Jellyfin through the SSO plugin, which is set up by hand in the Jellyfin UI ([below](#jellyfin-sso-plugin)). Synapse, Vaultwarden, PeerTube and Seerr are deliberately not connected, so existing logins keep working.

- Host: `r820`, `modules/features/kanidm.nix`, enabled in `hosts/r820/configuration.nix`.
- URL: `https://auth.derezzed.info` through the pfSense HAProxy. Backend: `192.168.1.4:8443`, reachable only from the HAProxy address (`networking.proxyBackendPorts`).
- TLS: Kanidm only serves HTTPS, even behind a proxy. `kanidm-tls-cert.service` creates a self-signed certificate once in `/var/lib/kanidm-tls` (ten years, never replaced; delete both files and restart `kanidm` to make a new one). HAProxy talks TLS to it without verifying it, and browsers only see HAProxy's certificate.
- Declarative: on every start the upstream provisioning step sets the `admin` and `idm_admin` passwords from sops and creates the groups `grafana_users`, `grafana_admins`, `jellyfin_users`, `jellyfin_admins`, `forgejo_users`, `arr_users`, the person `aljam` (member of all of them) and the OAuth2 clients `grafana`, `jellyfin`, `forgejo` and `oauth2_proxy` with their secrets. Anything removed from the Nix file is removed from Kanidm. People's own credentials (passkeys, passwords, TOTP) are not in Nix.
- Grafana (r730xd): `services.nixlab.grafana.kanidmUrl` turns on "Sign in with Kanidm". The local login form stays as the fallback (`aljam` with `grafana-admin-password`). Members of `grafana_admins` get Admin, other members of `grafana_users` get Viewer, and nobody else can sign in.
- Forgejo (r820): `modules.features.forgejo.kanidmUrl` makes `forgejo-bootstrap` add the login source `kanidm`. Local password sign-in is disabled (`ENABLE_INTERNAL_SIGNIN = false`), so Kanidm is the only interactive login; registration stays off ([below](#verify-forgejo-sso)).
- Homepage and the *arr apps (r730xd): `modules/features/sso-forward-auth.nix`. Only members of `arr_users` get past nginx. Sonarr, Radarr, Prowlarr, Lidarr, Bazarr and Homepage have their own login turned off behind it.
- Uptime Kuma (`status.derezzed.info`, r730xd): same Kanidm forward auth. Kuma has no OIDC or `Remote-User` login, so `uptime-kuma-provision.service` sets SQLite `disableAuth` and `trustProxy` after the daemon has created `kuma.db`. The first start of a new database still creates the schema; the oneshot then stops Kuma, writes the settings and Homepage monitors, and starts it again. Later boots skip that restart when the managed rows already match.

## Secrets to add for Forgejo and forward auth

Three new keys in existing files, no new file and no recipient change. Add them on the PR branch before merging, or activation fails (r820 for the first two, r730xd for the last two).

| File | Recipients | New key | Read by | Generate with |
|---|---|---|---|---|
| `secrets/kanidm.yaml` | aljam, r820 | `kanidm-forgejo-client-secret` | Kanidm and Forgejo (both r820) | `openssl rand -hex 32` |
| `secrets/monitoring.yaml` | aljam, r730, r730xd, r820 | `oauth2-proxy-client-secret` | Kanidm (r820) and oauth2-proxy (r730xd) | `openssl rand -hex 32` |
| `secrets/media.yaml` | aljam, r730xd | `oauth2-proxy-cookie-secret` | oauth2-proxy (r730xd) | `openssl rand -hex 16` (must be exactly 32 characters: oauth2-proxy only takes a 16, 24 or 32 byte secret) |

```fish
openssl rand -hex 32; openssl rand -hex 32; openssl rand -hex 16   # three values to paste
sops secrets/kanidm.yaml       # add: kanidm-forgejo-client-secret: <64 hex chars>
sops secrets/monitoring.yaml   # add: oauth2-proxy-client-secret: <64 hex chars>
sops secrets/media.yaml        # add: oauth2-proxy-cookie-secret: <32 hex chars>
git add secrets/kanidm.yaml secrets/monitoring.yaml secrets/media.yaml
```

None of the values is pasted anywhere by hand; Nix hands them to both sides.

## Secrets created in phase 1

One new file, plus one new key in the existing `secrets/monitoring.yaml`, which aljam, r730, r730xd and r820 can decrypt. Both hosts that need the Grafana client secret, Grafana on r730xd and Kanidm on r820, can already read `monitoring.yaml`. Create and change them on the branch before merging, or activation fails on r820 and r730xd. Use hex values (letters and digits only).

| File | Recipients | Keys |
|---|---|---|
| `secrets/kanidm.yaml` (new) | aljam, r820 | `kanidm-admin-password`, `kanidm-idm-admin-password`, `kanidm-jellyfin-client-secret` |
| `secrets/monitoring.yaml` (existing) | aljam, r730, r730xd, r820 | add `grafana-oidc-client-secret` |

```fish
for k in kanidm-admin-password kanidm-idm-admin-password kanidm-jellyfin-client-secret
    echo "$k: "(openssl rand -hex 32)
end > secrets/kanidm.yaml
sops --encrypt --in-place secrets/kanidm.yaml
head -3 secrets/kanidm.yaml          # must show ENC[...] values, not plain hex

openssl rand -hex 32                 # copy the output
sops secrets/monitoring.yaml         # add one top-level line: grafana-oidc-client-secret: <the value>
git add secrets/kanidm.yaml secrets/monitoring.yaml
```

(Or `sops secrets/kanidm.yaml` and type the three lines by hand.) Save the `admin` and `idm_admin` passwords in Vaultwarden. The Jellyfin value is pasted into the Jellyfin plugin later; `sops -d secrets/kanidm.yaml` shows it.

## pfSense (not managed here)

1. DNS: add `auth.derezzed.info` the same way as the other `*.derezzed.info` names (public record and, if you use one, the DNS Resolver host override).
2. Services > HAProxy > Backend, Add:
   - Name `kanidm`. Server list: Mode `active`, Name `r820`, Address `192.168.1.4`, Port `8443`, **Encrypt(SSL)** ticked, **SSL checks** ticked. Leave "Check certificate" unticked: the package then writes `ssl verify none`.
   - Health checking: Health check method `HTTP`, Http check method `GET`, "Url used by http check requests" `/status` (Kanidm answers `true`).
3. Services > HAProxy > Frontend, edit the shared HTTPS frontend that serves the other names:
   - Access Control lists: Name `auth`, Expression `Host matches`, Value `auth.derezzed.info`.
   - Actions: `Use Backend`, backend `kanidm`, condition `auth`.
   - Make sure "Use 'forwardfor' option" is ticked (it is a frontend setting). The package then adds `X-Forwarded-For` and sets `X-Forwarded-Proto`. Kanidm trusts `X-Forwarded-For` only from `192.168.1.1` (`http_client_address_info`), so its logs show the real client address.
   - The frontend certificate must cover `auth.derezzed.info` (a wildcard does).

Forgejo needs nothing in pfSense. Homepage and the *arr apps need one backend and six ACL changes ([below](#homepage-and-the-arr-apps-forward-auth)); Jellyfin needs the frame exception in [HAProxy lessons](#haproxy-lessons-pfsense).

Kanidm checks that the browser is on its origin, so it must be reached as `https://auth.derezzed.info`, not by IP. It is listed in `docs/public-endpoints.json`; the edge check follows redirects and expects the Kanidm login page (`200`).

## Deploy

Merge after the secrets are in the branch. Deploy r820 first (Kanidm must know a client before an app uses it), then r730xd:

```fish
nix run .#deploy -- (git rev-parse HEAD) r820
nix run .#deploy -- (git rev-parse HEAD) r730xd
```

On a brand-new database the first start cannot set the client secrets (the provisioning patch only takes effect from the second start), so `kanidm.service` fails once and restarts itself after 10 seconds. The r820 deploy may report that failure; check it settled:

```fish
ssh r820 systemctl status kanidm kanidm-tls-cert
ssh r820 journalctl -u kanidm -n 50 --no-pager
curl -sk https://192.168.1.4:8443/status        # true
curl -s https://auth.derezzed.info/status       # true, once pfSense is done
```

## First login (set aljam's credentials)

The person `aljam` exists but has no credentials. Create a reset token as `idm_admin` (password from `kanidm.yaml`), on r820 or any machine with the `kanidm` client:

```fish
set -x KANIDM_URL https://auth.derezzed.info
kanidm login -D idm_admin
kanidm person credential create-reset-token aljam -D idm_admin
```

Open the printed `https://auth.derezzed.info/ui/reset?token=…` link and enrol a passkey, or a password plus TOTP. Then sign in at `https://auth.derezzed.info` as `aljam`. For other admin tasks on r820 (groups, clients, `kanidm system oauth2 get <client>`), log in as `idm_admin` with the password from the host's own secret:

```fish
set -x KANIDM_URL https://auth.derezzed.info
set -x KANIDM_PASSWORD (sudo cat /run/secrets/kanidm-idm-admin-password)
kanidm login -D idm_admin
set -e KANIDM_PASSWORD
```

Before pfSense is set up, run the same commands on r820 with `set -x KANIDM_URL https://192.168.1.4:8443` and `--accept-invalid-certs`.

Break-glass, if nobody can log in: recover an account from the server itself. `kanidmd` prints a new random password.

```fish
ssh r820
set cfg (systemctl cat kanidm | string match -r '/nix/store/\S+-server.toml' | head -1)
sudo -u kanidm kanidmd recover-account -c $cfg aljam
```

Do not recover `admin` or `idm_admin` this way for long: the next restart sets them back to the sops values. To rotate them, change the sops value and deploy.

## Verify Grafana SSO

1. `https://grafana.derezzed.info/login` shows "Sign in with Kanidm" above the normal form.
2. Click it, sign in as `aljam` and accept the consent screen. Grafana creates the user `aljam@auth.derezzed.info` with the Admin role (Administration > Users). It is separate from the local `aljam` admin, which still works with the password form.
3. A member of `grafana_users` but not `grafana_admins` gets Viewer. Someone outside `grafana_users` is refused by Kanidm.

If it fails: `journalctl -u grafana -n 50` on r730xd and `journalctl -u kanidm -n 50` on r820. `redirect_uri` errors mean `root_url` and the client's `originUrl` differ. Grafana fetches the token from `https://auth.derezzed.info`, so r730xd must resolve and reach that name, like it does for the other public names.

## Adding a person

In `modules/features/kanidm.nix`, add them under `provision.persons` with the groups they need, deploy r820, then send them a reset token:

```nix
persons.alice = {
  displayName = "Alice";
  mailAddresses = [ "alice@example.com" ];
  groups = [ "grafana_users" ];
};
```

```fish
kanidm person credential create-reset-token alice -D idm_admin --ttl 86400
```

Grafana needs a mail address on every person.

## Adding an OIDC client

1. Add a group and, under `provision.systems.oauth2`, a client: `displayName`, `originUrl` (the exact redirect URL(s) the app uses), `originLanding`, `basicSecretFile` and `scopeMaps.<group> = [ "openid" "profile" "email" "groups" ]`. Add `preferShortUsername = true` if the app should see `alice` instead of `alice@auth.derezzed.info`.
2. Add the secret: a new key in `secrets/kanidm.yaml` if only Kanidm needs it (the app's value is pasted into its UI), or a new file readable by r820 and the app's host when NixOS configures the app, as `monitoring.yaml` does for Grafana (`.sops.yaml`, `scripts/sops_policy.py`, `sopsApprovedFiles` in `modules/features/sops.nix`, `sopsExpectedOwners` in `security-policy.nix` and `docs/SECRETS.md`).
3. Configure the app with: issuer/discovery `https://auth.derezzed.info/oauth2/openid/<client>/.well-known/openid-configuration`, authorize `https://auth.derezzed.info/ui/oauth2`, token `https://auth.derezzed.info/oauth2/token`, userinfo `https://auth.derezzed.info/oauth2/openid/<client>/userinfo`, client ID `<client>`. Kanidm enforces PKCE; only for an app that cannot do it, set `allowInsecureClientDisablePkce = true`.

Per-app notes are in the upstream [Kanidm OAuth2 examples](https://kanidm.github.io/kanidm/stable/integrations/oauth2/examples.html).

## Backups and restore

Kanidm writes a consistent online backup daily at 06:00 UTC to `/var/lib/kanidm/backups` and keeps seven. The restic job `kanidm` backs that directory up at 02:45 into `/var/lib/restic-backup/kanidm-repo`, with the usual verify and restore-test timers and alerts. To restore: get a backup file back with the [restic restore drill](restic-restore-drill.md), stop `kanidm`, run `sudo -u kanidm kanidmd database restore -c $cfg <file>` and start `kanidm` again. Everything in Nix is re-applied on start anyway; the backup matters for people's credentials and sessions.

Where the settings live:

- `modules/features/kanidm.nix`: `server.settings.online_backup`, daily 06:00 UTC, seven versions, in `/var/lib/kanidm/backups`.
- `hosts/r820/configuration.nix`: restic job `kanidm` at 02:45 into `/var/lib/restic-backup/kanidm-repo`.

Restore, step by step, on r820:

```fish
set cfg (systemctl cat kanidm | string match -r '/nix/store/\S+-server.toml' | head -1)
sudo systemctl stop kanidm
sudo -u kanidm kanidmd database restore -c $cfg /path/to/the/backup-file.json
sudo systemctl start kanidm
```

The backups are JSON files; use the newest one from before the problem.

## Monitoring

`kanidm.service` is in r820's derived upgrade-rollback list (a nightly upgrade that leaves it down is rolled back) and a failure raises `SystemdUnitFailed`. `tests/service-exposure.nix` checks that Kanidm is exposed only through port 8443 and binds an explicit address.

## Verify Forgejo SSO

1. Deploy r820. `forgejo-bootstrap` logs `Adding login source kanidm` (`journalctl -u forgejo-bootstrap -n 30`). It writes the source again only when the secret or the URL changes, because `forgejo admin auth` takes the secret in argv; a hash of both is kept in `/var/lib/forgejo/.bootstrap-oidc.sha256`.
2. `https://git.derezzed.info/user/login` shows "Sign in with kanidm". Click it, sign in as `aljam` and accept the consent screen.
3. Forgejo asks to link the account (registration is off): sign in with the local `aljam` password (and its 2FA, if set) once. After that the Kanidm button signs straight in.
4. Someone outside `forgejo_users` is refused by Kanidm.

If the bootstrap fails with a discovery error, r820 cannot reach `https://auth.derezzed.info` (Forgejo fetches the discovery document when the source is saved, and again on every login). `redirect_uri` errors in `journalctl -u kanidm` mean the source is not named exactly `kanidm`. Forgejo supports PKCE, which Kanidm enforces.

## Homepage and the *arr apps (forward auth)

None of them speak OIDC, so nginx on r730xd sits in front of them with `auth_request` to oauth2-proxy (`modules/features/sso-forward-auth.nix`):

- Hostnames: `home`, `sonarr`, `radarr`, `prowlarr`, `lidarr`, `bazarr`, `autobrr`, `qb` `.derezzed.info`, all on nginx `192.168.1.2:8090`. `sso-forward-auth` puts `8090` in `proxyBackendPorts`. The radio visualizer shares that listener and stays the default for any other hostname.
- Sign-in goes through `https://home.derezzed.info/oauth2/…`: the Kanidm client `oauth2_proxy` has one redirect URL, `https://home.derezzed.info/oauth2/callback`, and the `_oauth2_proxy` cookie is set for `.derezzed.info`, so one sign-in covers all eight. oauth2-proxy only lets in members of `arr_users` (`arr_users@auth.derezzed.info` in the groups claim) and uses PKCE.
- Sonarr, Radarr, Prowlarr and Lidarr run with `settings.auth.method = "External"` (`SONARR__AUTH__METHOD=External` and friends, which wins over `config.xml`), and Bazarr with `settings.auth.type = null` (`DYNACONF_AUTH__TYPE`), each only when its hostname is in `upstreams`. So after the Kanidm login the app opens directly. Homepage's own password gate (`HOMEPAGE_AUTH_*`) is off too, because Homepage is the portal and sits fully behind the Kanidm check, `/api` included. Its secrets are removed from the repository. Anyone who reaches an app on its own port directly skips every login. `/api` on Sonarr, Radarr, Prowlarr, Lidarr and Bazarr (`apiKeyApps` in `sso-forward-auth.nix`) accepts an `X-Api-Key` header without a browser login, because phone apps cannot follow Kanidm. autobrr accepts `X-API-Token` the same way. The `?apikey=` query form does not skip the login. Every other app, Cleanuparr included, needs the Kanidm login on every path. A request with no API key still has to pass the Kanidm check. Homepage's `/api` stays behind it.
- The direct app ports (8082, 8989, …) stay off `proxyBackendPorts` and on `internalOnlyPorts`. HAProxy must keep sending those hostnames to nginx on `8090`.
- Not covered: Seerr (below). Adding another app is one line in `upstreams` in `hosts/r730xd/configuration.nix` plus the pfSense ACL change.

pfSense, after r820 and r730xd are deployed:

1. Services > HAProxy > Backend, Add: Name `r730xd_sso`. Server list: Mode `active`, Name `r730xd`, Address `192.168.1.2`, Port `8090`, no SSL. Health check method `Basic` (or HTTP `GET /`, which the radio visualizer answers).
2. Services > HAProxy > Frontend, the shared HTTPS frontend: change the `Use Backend` action of the ACLs for `home`, `sonarr`, `radarr`, `prowlarr`, `lidarr` and `bazarr` to `r730xd_sso`. No new hostname, DNS record or certificate. Forgejo needs no pfSense change.
3. Apply, then open `https://sonarr.derezzed.info` in a private window: it should go to the Kanidm login, then straight to Sonarr.

Rollback: point those ACLs back at their old backends.

After the switch, check the status the edge-security job will see, and update `expected_status` in `docs/public-endpoints.json` if it changed (it follows redirects with `HEAD`, so it ends on the Kanidm login page):

```fish
for h in home sonarr radarr prowlarr lidarr bazarr
    echo $h (curl -sSIL -o /dev/null -w '%{http_code}' https://$h.derezzed.info)
end
```

If sign-in fails: `journalctl -u oauth2-proxy -n 50` and `journalctl -u nginx -n 50` on r730xd. A 403 after signing in means the person is not in `arr_users` (or the `groups` scope is missing). `invalid cookie secret` means `oauth2-proxy-cookie-secret` is not 16, 24 or 32 characters.

## Jellyfin SSO plugin

- The original plugin, [9p4/jellyfin-plugin-sso](https://github.com/9p4/jellyfin-plugin-sso), is **not compatible** with the Jellyfin in this nixpkgs (12.4): its newest release, 4.0.0.4, targets ABI 10.11.0.0, and Jellyfin 12 moved to .NET 10 and needs plugins rebuilt. Use the maintained fork [K0lin/jellyfin-plugin-sso](https://github.com/K0lin/jellyfin-plugin-sso) 5.1.x: Dashboard > Plugins > Repositories, add `https://raw.githubusercontent.com/k0lin/jellyfin-plugin-sso/manifest-release/manifest.json`, install "SSO Authentication" and restart Jellyfin.
- Kanidm side: client `jellyfin`, redirect URLs `https://jellyfin.derezzed.info/sso/OID/redirect/kanidm` and `…/sso/OID/r/kanidm`, `preferShortUsername`, scopes `openid profile groups` for `jellyfin_users`.

Plugin settings that work (Dashboard > Plugins > SSO-Auth):

| Setting | Value |
|---|---|
| Provider name | `kanidm` (exactly; it is part of the redirect URL) |
| OID Endpoint | `https://auth.derezzed.info/oauth2/openid/jellyfin` |
| OpenID Client ID | `jellyfin` |
| OID Secret | `kanidm-jellyfin-client-secret` (`sops -d secrets/kanidm.yaml`) |
| Enabled, Enable Authorization by Plugin | ticked |
| Request Additional Scopes | `groups` (without it Kanidm sends no groups claim and every role check fails) |
| Role Claim | `groups` |
| Roles | `jellyfin_users@auth.derezzed.info` |
| Admin Roles | `jellyfin_admins@auth.derezzed.info` |
| Scheme Override | `https` |

Role matching is exact: Kanidm sends group names as SPNs (`group@auth.derezzed.info`), not bare names. The plugin logs the claims it saw (`journalctl -u jellyfin | grep SSO`).

Login button: Dashboard > General > Branding, Login disclaimer:

```html
<form action="/sso/OID/start/kanidm"><button class="raised block emby-button button-submit">Sign in with Kanidm</button></form>
```

Existing local user: sign in with the Jellyfin password, open `https://jellyfin.derezzed.info/SSOViews/linking` and link it to `kanidm`, so the Kanidm login uses that account (libraries, history, admin) instead of creating a new user. If a separate SSO user was created first, give it library access under Dashboard > Users or delete it. If "Logging in…" or the linking page hangs in a normal tab but works in a private window, clear the site data for `jellyfin.derezzed.info` (padlock > Clear cookies and site data).

Jellyfin apps (TV, phone) cannot do a browser login; they keep using Jellyfin passwords or Quick Connect.

## Seerr

Seerr in nixpkgs is 3.5.2, which has no OIDC; upstream only has a `preview-new-oidc` build. It stays on its Jellyfin login and is not behind forward auth, because its users sign in with Jellyfin accounts that are not in Kanidm. A user who only has SSO cannot use Seerr.

## HAProxy lessons (pfSense)

- Kanidm backend: Kanidm only serves TLS, so the backend server needs **Encrypt(SSL)** with `ssl verify none` ("Check certificate" unticked). Without it HAProxy speaks plain HTTP to port 8443 and gets errors.
- pfSense keeps server state across reloads in `/tmp/haproxy_server_state`, which can keep the old SSL setting of a server after you change it. If a backend change does not take effect: Status > Services, stop HAProxy, run `rm /tmp/haproxy_server_state` (Diagnostics > Command Prompt), start HAProxy.
- The shared frontend sets `X-Frame-Options: DENY` on every response. The Jellyfin SSO plugin finishes the login in a frame of Jellyfin itself, so Jellyfin needs `SAMEORIGIN`. In the frontend's advanced pass-thru, after the existing stickers exception:

```
acl is_jellyfin var(txn.txnhost) -m str -i jellyfin.derezzed.info
http-response set-header X-Frame-Options "SAMEORIGIN" if is_jellyfin
```

  This is a documented exception in `docs/PUBLIC_SERVICES.md`.

## Files

- `modules/features/kanidm.nix`: server, provisioning, certificate oneshot.
- `modules/features/grafana/default.nix`: `services.nixlab.grafana.kanidmUrl` and the `auth.generic_oauth` block.
- `modules/features/forgejo.nix`, `forgejo-bootstrap.sh`: `modules.features.forgejo.kanidmUrl` and the `kanidm` login source.
- `modules/features/sso-forward-auth.nix`: oauth2-proxy and the nginx hosts on :8090.
- `hosts/r820/configuration.nix`: enable, Forgejo `kanidmUrl` and restic job; `hosts/r730xd/configuration.nix`: Grafana `kanidmUrl` and the forward-auth `upstreams`.
