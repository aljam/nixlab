# Paperless-ngx

Paperless-ngx on `r730xd` stores documents under `/mnt/media/paperless`. The public hostname is `https://paperless.derezzed.info`. Kanidm sign-in is the oauth2-proxy gate in `modules/features/sso-forward-auth.nix` (`arr_users`), not a Paperless OIDC client. nginx passes the Kanidm SPN as `Remote-User` (`aljam@auth.derezzed.info`). Paperless listens on `127.0.0.1:28981` only.

Do not add port `28981` to `networking.proxyBackendPorts`. HAProxy must send `paperless.derezzed.info` to the existing `r730xd_sso` backend (`192.168.1.2:8090`). Direct access to `28981` would skip Kanidm.

## Secrets to add before deploying r730xd

Two new keys in the existing `secrets/media.yaml` (recipients: aljam, r730xd). No new file and no recipient change. Add them on the branch before merging, or activation fails.

| File | New key | Owner | Generate with |
|---|---|---|---|
| `secrets/media.yaml` | `paperless-admin-password` | `paperless` | `openssl rand -hex 32` |
| `secrets/media.yaml` | `paperless-secret-key` | `paperless` | `openssl rand -hex 32` |

```fish
openssl rand -hex 32; openssl rand -hex 32
sops secrets/media.yaml   # add paperless-admin-password and paperless-secret-key
git add secrets/media.yaml
```

Nix reads `paperless-admin-password` as `services.paperless.passwordFile` for superuser `aljam@auth.derezzed.info` (`PAPERLESS_ADMIN_USER`) and writes `paperless-secret-key` into a sops template used as `environmentFile`. Neither value belongs in the Nix store or in this repository in plaintext.

Save the admin password in Vaultwarden. After Kanidm sign-in, Paperless maps `Remote-User` to that same `aljam@auth.derezzed.info` superuser. The password remains the break-glass login if you ever reach the loopback port on the host.

## pfSense HAProxy (not managed here)

HAProxy is on `192.168.1.1`. After r730xd is deployed:

1. DNS: add `paperless.derezzed.info` the same way as the other `*.derezzed.info` names (public record and, if you use one, the DNS Resolver host override). The frontend certificate must cover that name (a wildcard does).
2. Services > HAProxy > Frontend, edit the shared HTTPS frontend:
   - Access Control lists: Name `paperless`, Expression `Host matches`, Value `paperless.derezzed.info`.
   - Actions: `Use Backend`, backend `r730xd_sso`, condition `paperless`.
3. Apply, then open `https://paperless.derezzed.info` in a private window: it should go to the Kanidm login, then to Paperless.

The `r730xd_sso` backend already exists for Homepage and the *arr apps (`192.168.1.2` port `8090`, no SSL). Do not create a backend to port `28981`.

Until that ACL is in place, `docs/public-endpoints.json` will fail the edge-security probe for this hostname.

## Backups

The restic job `paperless` on r730xd backs up `/mnt/media/paperless` at 03:30. That tree includes the data directory, media, consume folder, and the exporter output under `/mnt/media/paperless/export`. Restore with the [restic restore drill](restic-restore-drill.md).

## Verify

```fish
ssh r730xd systemctl status paperless-web paperless-scheduler paperless-consumer paperless-task-queue
curl -sSIL -o /dev/null -w '%{http_code}' https://paperless.derezzed.info
```

A 403 after Kanidm sign-in means the person is not in `arr_users`. Paperless `/api` stays behind Kanidm as well: the *arr `X-Api-Key` bypass is not used, because Paperless authenticates API tokens with `Authorization`.
