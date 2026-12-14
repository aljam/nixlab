# Single sign-on (Kanidm)

Kanidm on r820 is the OIDC provider for the homelab. Phase 1 covers Grafana. The Jellyfin client is provisioned too, for the SSO plugin, which is set up by hand in the Jellyfin UI ([below](#jellyfin-sso-plugin)). Synapse, Vaultwarden and PeerTube are deliberately not connected, so existing logins keep working.

- Host: `r820`, `modules/features/kanidm.nix`, enabled in `hosts/r820/configuration.nix`.
- URL: `https://auth.derezzed.info` through the pfSense HAProxy. Backend: `192.168.1.4:8443`, reachable only from the HAProxy address (`networking.proxyBackendPorts`).
- TLS: Kanidm only serves HTTPS, even behind a proxy. `kanidm-tls-cert.service` creates a self-signed certificate once in `/var/lib/kanidm-tls` (ten years, never replaced; delete both files and restart `kanidm` to make a new one). HAProxy talks TLS to it without verifying it, and browsers only see HAProxy's certificate.
- Declarative: on every start the upstream provisioning step sets the `admin` and `idm_admin` passwords from sops and creates the groups `grafana_users`, `grafana_admins`, `jellyfin_users`, `jellyfin_admins`, the person `aljam` (member of all four) and the OAuth2 clients `grafana` and `jellyfin` with their secrets. Anything removed from the Nix file is removed from Kanidm. People's own credentials (passkeys, passwords, TOTP) are not in Nix.
- Grafana (r730xd): `services.nixlab.grafana.kanidmUrl` turns on "Sign in with Kanidm". The local login form stays as the fallback (`aljam` with `grafana-admin-password`). Members of `grafana_admins` get Admin, other members of `grafana_users` get Viewer, and nobody else can sign in.

## Secrets to create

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

Kanidm checks that the browser is on its origin, so it must be reached as `https://auth.derezzed.info`, not by IP. Do not add it to `docs/public-endpoints.json` until it is live, or the edge-security job fails.

## Deploy

Merge after the two secret files are in the branch. Deploy r820 first, then r730xd:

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

Open the printed `https://auth.derezzed.info/ui/reset?token=…` link and enrol a passkey, or a password plus TOTP. Then sign in at `https://auth.derezzed.info` as `aljam`. Before pfSense is set up, run the same commands on r820 with `set -x KANIDM_URL https://192.168.1.4:8443` and `--accept-invalid-certs`.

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

## Monitoring

`kanidm.service` is in r820's derived upgrade-rollback list (a nightly upgrade that leaves it down is rolled back) and a failure raises `SystemdUnitFailed`. `tests/service-exposure.nix` checks that Kanidm is exposed only through port 8443 and binds an explicit address.

## Next steps (not in phase 1)

### Forgejo

Forgejo has no NixOS option for login sources. They are created with `forgejo admin auth add-oauth` or the web UI, so it would mean more logic in `forgejo-bootstrap.sh` (and a Forgejo-readable copy of a client secret). When wanted: add a `forgejo` client with `originUrl = "https://git.derezzed.info/user/oauth2/kanidm/callback"`, then add the login source by hand once (Site Administration > Identity & Access > Authentication sources, provider "OpenID Connect", auto-discovery URL `https://auth.derezzed.info/oauth2/openid/forgejo/.well-known/openid-configuration`). Kanidm's Gitea notes say Gitea cannot do PKCE; test with PKCE first and only disable it for this client if Kanidm logs `No PKCE code challenge`.

### Jellyfin SSO plugin

- The original plugin, [9p4/jellyfin-plugin-sso](https://github.com/9p4/jellyfin-plugin-sso), is **not compatible** with the Jellyfin in this nixpkgs (12.4): its newest release, 4.0.0.4, targets ABI 10.11.0.0 ([manifest](https://raw.githubusercontent.com/9p4/jellyfin-plugin-sso/manifest-release/manifest.json)), and Jellyfin 12 moved to .NET 10 and needs plugins rebuilt.
- The maintained fork [K0lin/jellyfin-plugin-sso](https://github.com/K0lin/jellyfin-plugin-sso) 5.1.x targets ABI 12.0.0.0. In Jellyfin, Dashboard > Plugins > Repositories, add `https://raw.githubusercontent.com/k0lin/jellyfin-plugin-sso/manifest-release/manifest.json`, install "SSO Authentication" and restart Jellyfin. Its 5.1.0 release notes also close a hole where SSO-created accounts could be signed into with an empty password.
- Kanidm side: already provisioned as client `jellyfin` with redirect URLs `https://jellyfin.derezzed.info/sso/OID/redirect/kanidm` and `…/sso/OID/r/kanidm` (the plugin's `/sso/OID/redirect/<PROVIDER_NAME>` format), `preferShortUsername`, and scopes `openid profile groups` for `jellyfin_users`.
- Plugin provider (name it exactly `kanidm`), from the plugin's Kanidm notes: OID Endpoint `https://auth.derezzed.info/oauth2/openid/jellyfin/`, Client ID `jellyfin`, Secret = `kanidm-jellyfin-client-secret`, Enable Authorization on, Role Claim `groups`, Roles `jellyfin_users@auth.derezzed.info` and `jellyfin_admins@auth.derezzed.info`, Admin Roles `jellyfin_admins@auth.derezzed.info`, scope `groups`, default username claim `preferred_username`.
- Jellyfin apps (TV, phone) cannot do a browser login; they keep using Jellyfin passwords or Quick Connect. Seerr signs in with Jellyfin credentials, so a user who only has SSO cannot use Seerr.

### Homepage

Homepage 2.x (nixpkgs has 2.9.1) supports OIDC natively in its existing auth gate: add `HOMEPAGE_OIDC_ISSUER=https://auth.derezzed.info/oauth2/openid/homepage`, `HOMEPAGE_OIDC_CLIENT_ID=homepage` and `HOMEPAGE_OIDC_CLIENT_SECRET` to the `homepage-auth-env` template, and a `homepage` client with `originUrl = "https://home.derezzed.info/api/auth/callback/homepage-oidc"` ([Homepage docs](https://github.com/gethomepage/homepage/blob/main/docs/installation/index.md)). Its secret would need a file readable by r820 and r730xd. No pfSense change.

### Seerr

Seerr in nixpkgs is 3.5.2, which has no OIDC; upstream only has a `preview-new-oidc` build. Leave it on its Jellyfin login until OIDC is in a release.

### Sonarr, Radarr, Prowlarr, Lidarr (and Bazarr): forward auth

None of them speak OIDC. They support `AuthenticationMethod` `External`, set in `config.xml` only, which turns their own login off so a proxy can do it ([Servarr FAQ](https://wiki.servarr.com/sonarr/faq-v4)). Readarr is not in this repository.

Today HAProxy sends each `*arr` hostname straight to its port on r730xd (`servarr.nix` puts them in `proxyBackendPorts`). nginx already runs on r730xd, so the smallest change is nginx in front of them with `auth_request` to oauth2-proxy (`services.oauth2-proxy` and its `nginx.virtualHosts` integration in nixpkgs), and one pfSense change. Sketch for r730xd:

```nix
services.oauth2-proxy = {
  enable = true;
  provider = "oidc";
  clientID = "arr";
  oidcIssuerUrl = "https://auth.derezzed.info/oauth2/openid/arr";
  clientSecretFile = config.sops.secrets.arr-oidc-client-secret.path; # new file for r820 + r730xd
  keyFile = config.sops.templates.oauth2-proxy-env.path;               # OAUTH2_PROXY_COOKIE_SECRET=...
  scope = "openid email groups";
  email.domains = [ "*" ];
  reverseProxy = true;
  cookie.domain = ".derezzed.info";
  extraConfig.whitelist-domain = ".derezzed.info";
  nginx.virtualHosts = lib.genAttrs (map (n: "${n}.derezzed.info") [ "sonarr" "radarr" "prowlarr" "lidarr" ]) (_: {
    allowed_groups = [ "arr_users@auth.derezzed.info" ];
  });
};

services.nginx.virtualHosts = lib.mapAttrs' (name: port: lib.nameValuePair "${name}.derezzed.info" {
  listen = [ { addr = config.networking.servicesBindAddress; port = 8090; } ];
  locations."/".proxyPass = "http://127.0.0.1:${toString port}";
  # API calls carry the app's API key; keep phone apps and Homepage widgets working.
  locations."/api".proxyPass = "http://127.0.0.1:${toString port}";
  locations."/api".extraConfig = "auth_request off;";
}) { sonarr = 8989; radarr = 7878; prowlarr = 9696; lidarr = 8686; };
```

plus a Kanidm client `arr` with group `arr_users` and `originUrl` listing `https://<app>.derezzed.info/oauth2/callback` for each app, port 8090 in `proxyBackendPorts`, and `AuthenticationMethod` `External` in each app once it works. Check the exact oauth2-proxy option names and redirect handling against nixpkgs when building it.

pfSense: one backend `r730xd_sso` (`192.168.1.2:8090`, no SSL), and change the `Use Backend` action of the sonarr, radarr, prowlarr and lidarr ACLs to it. Rollback is pointing them back. Doing forward auth in HAProxy itself would need the Lua auth-request script, which the pfSense package does not configure from the GUI, and oauth2-proxy on its own as the backend routes upstreams by path, not by hostname ([oauth2-proxy Upstream](https://oauth2-proxy.github.io/oauth2-proxy/configuration/alpha-config#upstream)), so it would take one instance per app. nginx on r730xd is the smaller change.

## Files

- `modules/features/kanidm.nix`: server, provisioning, certificate oneshot.
- `modules/features/grafana/default.nix`: `services.nixlab.grafana.kanidmUrl` and the `auth.generic_oauth` block.
- `hosts/r820/configuration.nix`: enable and restic job; `hosts/r730xd/configuration.nix`: `kanidmUrl`.
