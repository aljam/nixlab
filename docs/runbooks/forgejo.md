# Forgejo (GitHub mirror on r820)

Forgejo holds an automatic pull mirror of `aljam/nixlab` (every branch and tag), so the flake and its history survive a GitHub outage or account lockout. It is a backup, not a place to work: pushes to the mirror are rejected by Forgejo, and the next sync would overwrite them anyway.

- Host: `r820`, `modules/features/forgejo.nix`, enabled in `hosts/r820/configuration.nix`.
- URL: `https://git.derezzed.info`. It is private: registration is off, sign-in is required to view anything, and there is no SSH server (git over HTTPS only). It is listed in `docs/public-endpoints.json` because the hostname is publicly reachable; the edge check expects `200`.
- Backend: `r820` fleet address, port 3000, reachable only from the pfSense HAProxy address (`networking.proxyBackendPorts`).
- Database: SQLite in `/var/lib/forgejo`.
- Expected memory: about 150 to 250 MB resident while idle. A sync that fetches a lot briefly adds a git process of a few hundred MB.

## How the mirror works

1. `forgejo.service` starts and migrates its database.
2. `forgejo-bootstrap.service` (a oneshot that stays "active") runs after it. It:
   - creates the admin user `aljam` if it is missing, then sets its password from the sops secret `forgejo-admin-password` through the API;
   - creates the mirror `aljam/nixlab` with `POST /api/v1/repos/migrate` (`mirror = true`, private, from `https://github.com/aljam/nixlab.git`), or, if it exists, makes sure its interval is correct.
3. Forgejo fetches from GitHub on its own every hour. Nothing else needs to run.

The script is idempotent. It runs at boot and on every deploy that changes it, and `sudo systemctl restart forgejo-bootstrap` runs it again. Changing the secret value restarts it, which is how the password is rotated. The password never appears in argv, the environment or the Nix store: it is a systemd credential, and the script sends it in an HTTP header read from a file.

Pull mirrors can only be created through the web UI or API, which is why this is a script rather than NixOS options. The source must be a public GitHub repository. A private source would need a token.

## Secret to add

`forgejo-admin-password` in its own file, `secrets/forgejo.yaml`, encrypted only for the operator and `r820` (see `.sops.yaml`). The file is created by the operator, not by the pull request. Create it on the branch before merging, or `r820` cannot decrypt it at activation. In fish:

```fish
openssl rand -hex 32          # copy the output
sops secrets/forgejo.yaml     # new file: add one top-level line: forgejo-admin-password: <the value>
```

Use a letters-and-digits value such as hex. Save the same value in Vaultwarden to sign in at `https://git.derezzed.info` as `aljam`.

## Actions runner (CI on r820)

`modules/features/forgejo-runner.nix` runs one Forgejo Actions runner on r820, enabled in `hosts/r820/configuration.nix`. It runs `.forgejo/workflows/ci.yml` for the mirror: a `nix fmt` check and an evaluation of r820 and r730xd (nothing is built). Forgejo ignores `.github/workflows` when a repository has a `.forgejo/workflows` directory, so the GitHub security workflows never run on the mirror, and the workflow uses no secrets and no third-party actions.

- **How jobs run:** label `nixos:host`, capacity 1, one job at a time. Jobs run directly on r820 as the user `forgejo-runner` (in the `users` group, which `nix.settings.allowed-users` requires) and build through the Nix daemon. There are no containers. The unit is limited to 8 GB of memory and 400% CPU, uses the repository's systemd hardening baseline, and opens no listening port (the act cache server is off).
- **Registration:** `forgejo-bootstrap` enables Actions on the mirror and registers the runner for `aljam/nixlab` only, with Forgejo's shared-secret method. The secret reaches it on stdin (never argv) as a systemd credential; the runner reads the same secret as its token. When the mirror syncs a new commit on `main`, Forgejo runs the workflow.
- **Secret:** `forgejo-runner-secret`, a second key in `secrets/forgejo.yaml` next to the admin password. Add it before merging, or r820 cannot decrypt it at activation. It must be 40 hex characters that start with `a3f1c90e5b7d2468` (those 16 characters are the runner's identifier; the runner's UUID in `forgejo-runner.nix` is their hex encoding, and bootstrap fails with a clear message if they do not match). In fish:

```fish
echo a3f1c90e5b7d2468(openssl rand -hex 12)    # 40 characters; copy the output
sops secrets/forgejo.yaml                      # add a line: forgejo-runner-secret: <the value>
```

- **Rotate:** keep the first 16 characters and change the last 24, edit the sops file and deploy. Bootstrap re-registers and both units restart.
- **Verify after a deploy:**

```bash
systemctl status forgejo-bootstrap forgejo-runner-r820
journalctl -u forgejo-bootstrap -n 30 --no-pager      # "Registering runner r820 ..."
journalctl -u forgejo-runner-r820 -n 30 --no-pager    # "declared successfully"
```

  In the web UI the runner appears (idle) under `aljam/nixlab` → Settings → Actions → Runners. Run the workflow by hand from the repository's Actions tab ("Run workflow"), or wait for the next mirror sync of `main`.
- **Jobs fetch the commit** from `https://git.derezzed.info` (the Forgejo `ROOT_URL`), so r820 must resolve that name and trust its certificate (the pfSense DNS record and HAProxy backend from [pfSense and DNS](#pfsense-and-dns-not-managed-here) are needed, and the pfSense CA is installed on the servers).
- **Failures** show up as `SystemdUnitFailed` for the units above. A failing job is not an alert; it shows in the Forgejo Actions tab only.

## Backups

`services.forgejo.dump` writes a consistent archive (database, repositories, configuration) to `/var/lib/forgejo/dump` at 01:30 and tmpfiles deletes archives older than three days. The restic job `forgejo` backs that directory up at 02:15 into its own repository `/var/lib/restic-backup/forgejo-repo`, with the usual verify and restore-test timers and the `ResticBackupFailed` and `ResticBackupStale` alerts. A failed `forgejo-bootstrap` is reported by `SystemdUnitFailed`. The restic repository is on r820 itself like every other one (see [Backups](../BACKUPS.md)); the mirror's real source of truth is GitHub.

## Verify after a deploy

```bash
systemctl status forgejo forgejo-bootstrap
journalctl -u forgejo-bootstrap -n 30 --no-pager
curl -s http://$(hostname -I | cut -d' ' -f1):3000/api/healthz
systemctl list-timers forgejo-dump 'restic-backup-forgejo*'
```

In the web UI, `aljam/nixlab` shows the mirror icon and the time of the last sync; "Synchronize now" in the repository settings forces one. To compare with GitHub:

```bash
git ls-remote https://github.com/aljam/nixlab.git refs/heads/main
git ls-remote https://git.derezzed.info/aljam/nixlab.git refs/heads/main   # asks for the admin credentials
```

## pfSense and DNS (not managed here)

Add a DNS record for `git.derezzed.info`, a HAProxy backend for the `r820` address on port 3000, and a frontend with the existing certificate. Restrict the frontend to LAN and Tailscale sources if it should not be reachable from the Internet.

## Restore

Normally nothing needs restoring: deploy the flake and `forgejo-bootstrap` recreates the admin user and the mirror, and Forgejo re-fetches every branch from GitHub. The dump only matters for anything created by hand in Forgejo. Restore it with the [restic restore drill](restic-restore-drill.md) (repository `/var/lib/restic-backup/forgejo-repo`, path `/var/lib/forgejo/dump`), then follow the upstream Forgejo "backup and restore" documentation to unpack the archive.
