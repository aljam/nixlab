# Secrets and SOPS

How secrets are stored, who can decrypt them, and how to add, rotate and recover them. This page never contains secret values, and neither should anything derived from it.

This page documents `main` at commit `abb49ec`. Changes proposed by open pull requests are marked and collected in [Pending changes](PENDING-CHANGES.md).

- [Rules](#rules)
- [Model](#model)
- [Personal key split](#personal-key-split)
- [Who can decrypt what](#who-can-decrypt-what)
- [Declared secrets](#declared-secrets)
- [Enforcement](#enforcement)
- [Add a secret](#add-a-secret)
- [Add a host recipient](#add-a-host-recipient)
- [Rotate a secret](#rotate-a-secret)
- [Change recipients](#change-recipients)
- [Recipient audit](#recipient-audit)
- [Replace or rebuild a host](#replace-or-rebuild-a-host)
- [Recovery drill](#recovery-drill)
- [Suspected exposure](#suspected-exposure)
- [Root-owned secrets](#root-owned-secrets)
- [Observations](#observations)

## Rules

| Rule | Why |
|---|---|
| Never open, print or paste decrypted secrets into issues, pull requests, chat, logs or AI tools. `AGENTS.md` forbids agents from reading `secrets/**` | Decrypted values are credentials. Any copy outside the host that needs it widens the blast radius |
| Commit only SOPS-encrypted `secrets/*.yaml`, `secrets/radio.yaml.example` (an example template; not inspected for this documentation), `secrets/deploy_authorized_key.pub` (a public key) and `.sops.yaml` | These are the only files in `secrets/` designed to be in Git |
| Never commit private keys, `.env` files, `*.key`, `*.pem`, `*.p12`, `*.pfx`, age identity files, or SSH private keys | `.gitignore` excludes common patterns, but ignore rules are not a control. `gitleaks` runs in CI ([Testing and CI](TESTING-AND-CI.md)) |
| Prefer a dedicated service user as owner. Root ownership needs an allowlist entry | See [Root-owned secrets](#root-owned-secrets) |
| Grant a host access to a secret file only when it declares a secret from it | Least privilege. See [Observations](#observations) for current exceptions |
| Do not inspect encrypted files with tools that decrypt unless you are authorized to do so for that file | Decryption needs your own age identity and is audited by nothing but your discipline |

## Model

- Encryption uses [SOPS](https://github.com/getsops/sops) with age recipients. [`sops-nix`](https://github.com/Mic92/sops-nix) decrypts at activation and places secrets under `/run/secrets` (a tmpfs) with the declared owner, group and mode.
- Each host's age identity is derived by `sops-nix` from the host's SSH Ed25519 host key. This repository sets no `sops.age.*` option, so the `sops-nix` defaults apply. A host that loses its host key loses access to its secrets ([Replace or rebuild a host](#replace-or-rebuild-a-host)).
- The administrator (`aljam`) is a recipient of every secret file and edits files with `sops`. The operator identity is not a NixOS host.
- `.sops.yaml` defines one explicit creation rule per secret file. There is no fallback rule. A new file without a rule cannot be created by accident with the wrong recipients, and CI rejects a broad fallback.
- Secret files are scoped by trust boundary and service, not by host. The same file may be decrypted by several hosts when they share a service.
- Every `sops.secrets` entry declares its file, owner and group through `mkSecret` ([Modules](MODULES.md#shared-arguments-and-helpers)) with mode `0400`.

## Personal key split

The personal recipient `&aljam` in `.sops.yaml` is the SSH login key `aljam@navi`, the same key `users/aljam/nixos.nix` authorizes on every host. Whoever steals that one private key can log in as a wheel user and decrypt every secret file, including all ciphertext already in the public history. A separate age key, ideally on a hardware token, splits the two.

How to switch, in one pull request (needs `sops`, `age` and optionally `age-plugin-yubikey`):

1. Create the key on a trusted machine: `age-keygen -o ~/.config/sops/age/keys.txt` (or `age-plugin-yubikey` for a hardware-backed identity). Back the identity up offline.
2. In `.sops.yaml`, replace the value of the `&aljam` anchor with the new `age1...` public key. Keep the alias name `aljam` so `scripts/sops_policy.py`, `sopsApprovedFiles` and the CI recipient check need no change.
3. Re-wrap every file with your current SSH identity still available: `for f in secrets/*.yaml; do sops updatekeys -y "$f"; done`. This changes recipients only, not secret values.
4. Check that the new key alone decrypts, for example as another local user with only `keys.txt`: `SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt sops -d secrets/common.yaml >/dev/null`.
5. Commit `.sops.yaml` and `secrets/`. Hosts are unaffected because their recipients do not change.

The old SSH key still opens every older ciphertext in git history, so rotate the secrets that matter afterwards ([Rotate a secret](#rotate-a-secret)). Roll back by reverting the commit: the previous files are still encrypted to the SSH key.

## Who can decrypt what

Source: `.sops.yaml` creation rules, which `sopsApprovedFiles` in `modules/features/sops.nix` and `scripts/sops_policy.py` must match. `aljam` is a recipient of every file and is omitted from the columns.

| File | navi | oryx | r730 | r730xd | r820 | Purpose |
|---|---|---|---|---|---|---|
| `secrets/common.yaml` | yes | yes | yes | yes | yes | User password, OpenCode and Inkling credentials |
| `secrets/nas.yaml` | yes | yes | no | no | no | NAS credentials (desktops mount the NAS) |
| `secrets/backups.yaml` | yes | yes | no | yes | yes | Restic repository password; replication password |
| `secrets/monitoring.yaml` | no | no | yes | yes | yes | Grafana, Alertmanager relay URL, the Kanidm OAuth2 client secrets of Grafana and oauth2-proxy (apps on r730xd, Kanidm on r820) |
| `secrets/matrix.yaml` | no | no | no | yes | yes | Matrix, LiveKit and CA material |
| `secrets/vaultwarden.yaml` | no | no | no | yes | yes | Vaultwarden admin token |
| `secrets/acme.yaml` | no | no | no | no | yes | Certificate material for the mail stack (only consumer is the removed mail stack) |
| `secrets/media.yaml` | no | no | no | yes | no | Radarr API key for Recyclarr (the consumer is disabled on `main`), oauth2-proxy cookie secret |
| `secrets/radio.yaml` | no | no | no | yes | no | Icecast passwords |
| `secrets/peertube.yaml` | no | no | no | yes | no | PeerTube secrets and database password |
| `secrets/forgejo.yaml` | no | no | no | no | yes | Forgejo admin password and Actions runner secret (r820) |
| `secrets/kanidm.yaml` | no | no | no | no | yes | Kanidm `admin` and `idm_admin` passwords, Jellyfin and Forgejo OAuth2 client secrets (r820) |
| `secrets/ups.yaml` | no | no | yes | yes | yes | NUT passwords for the rack UPS (r820 primary; r730 and r730xd secondaries) |

Recipient lists are public keys and are safe to document. The key values are not reproduced here.

## Declared secrets

Every `sops.secrets` declaration in the repository on `main`, with its decrypting host. "Declared on" is the set of hosts that import the declaring module.

| Secret | File | Owner | Restarts on change | Declared on |
|---|---|---|---|---|
| `aljam_password` | `common.yaml` | `aljam` | none (exempt) | all hosts (`users/aljam/nixos.nix`) |
| `inkling_api_key` | `common.yaml` | `inkling-inference` on r730; `aljam` on desktops | `inkling-inference` on r730; none on desktops (exempt) | r730, navi, oryx |
| `perplexity_api_key`, `github_mcp_token` | `common.yaml` | `aljam` | none (exempt) | navi, oryx |
| `nas-credentials` | `nas.yaml` | `root` (allowlisted) | none | navi, oryx |
| `restic-backup-password` | `backups.yaml` | `restic-backup` | none (exempt) | every host that enables `restic-backup` (r730xd, r820, navi, oryx) |
| `restic-replication-password` | `backups.yaml` | replication user | n/a | not enabled anywhere |
| `grafana-admin-password`, `grafana-secret-key` | `monitoring.yaml` | `grafana` | `grafana.service` | r730xd |
| `ntfy-url` | `monitoring.yaml` | `alertmanager` | `ntfy-alert-relay.service` | r730xd |
| `matrix-synapse-registration-shared-secret`, `matrix-synapse-db-config`, `matrix-recaptcha-site-key`, `matrix-recaptcha-secret-key` | `matrix.yaml` | `matrix-synapse` | `matrix-synapse.service` | r730xd |
| `pfsense-root-ca-matrix` | `matrix.yaml` | `matrix-synapse` | `matrix-synapse.service` | r730xd |
| `pfsense-root-ca-prometheus` | `matrix.yaml` | `prometheus` | `prometheus.service` | r730xd |
| `livekit-jwt-env` | `matrix.yaml` | `root` (allowlisted) | `livekit.service`, `lk-jwt-service.service` | r730xd |
| `livekit-as-token`, `livekit-hs-token` | `matrix.yaml` | `matrix-synapse` | `matrix-synapse.service`, `podman-lk-jwt-service.service` | r730xd |
| `vaultwarden-admin-token` | `vaultwarden.yaml` | `vaultwarden` | `vaultwarden.service` | r730xd |
| `forgejo-admin-password` | `forgejo.yaml` | `forgejo` | `forgejo-bootstrap.service` | r820 |
| `kanidm-admin-password`, `kanidm-idm-admin-password`, `kanidm-jellyfin-client-secret` | `kanidm.yaml` | `kanidm` | `kanidm.service` | r820 |
| `kanidm-grafana-client-secret` | `monitoring.yaml` (key `grafana-oidc-client-secret`) | `kanidm` | `kanidm.service` | r820 |
| `grafana-oidc-client-secret` | `monitoring.yaml` | `grafana` | `grafana.service` | r730xd |
| `kanidm-forgejo-client-secret` | `kanidm.yaml` | `kanidm` | `kanidm.service` | r820 |
| `forgejo-oidc-client-secret` | `kanidm.yaml` (key `kanidm-forgejo-client-secret`) | `forgejo` | `forgejo-bootstrap.service` | r820 |
| `kanidm-oauth2-proxy-client-secret` | `monitoring.yaml` (key `oauth2-proxy-client-secret`) | `kanidm` | `kanidm.service` | r820 |
| `oauth2-proxy-client-secret` | `monitoring.yaml` | `oauth2-proxy` | `oauth2-proxy.service` | r730xd |
| `oauth2-proxy-cookie-secret` | `media.yaml` | `oauth2-proxy` | `oauth2-proxy.service` | r730xd |
| `forgejo-runner-secret` | `forgejo.yaml` | `forgejo` | `forgejo-bootstrap.service`, `forgejo-runner-r820.service` | r820 |
| `ups-primary-password` | `ups.yaml` | `nutmon` | `upsd.service`, `upsmon.service` | r820 |
| `ups-secondary-password` | `ups.yaml` | `nutmon` | `upsmon.service` (and `upsd.service` on r820) | r820, r730, r730xd |
| `peertube-secrets`, `peertube-db-password` | `peertube.yaml` | `peertube` | `peertube.service` | r730xd |
| `icecast_source_password`, `icecast_admin_password` | `radio.yaml` | `icecast` (group `radio`) | `icecast.service`, `liquidsoap-radio.service` | r730xd |
| `radarr_api_key` | `media.yaml` | `recyclarr` | `recyclarr.service` | none: declared only when `modules.features.recyclarr.enable` is set, and nothing sets it |

Notes:

- The `restartUnits` names for `livekit-jwt-env` look like `livekit.service` and `lk-jwt-service.service`. The containers are declared with `virtualisation.oci-containers`, which names units `podman-<name>.service` by default. Whether the restart takes effect is an open question ([KG-11](KNOWN-GAPS.md#kg-11-restartunits-names-that-may-not-match-actual-units)).
- `inkling_api_key` has two declaring modules with different owners on different hosts. They write the same path (`/run/secrets/inkling_api_key`) and never coexist on one host.
- Merged [#919](https://github.com/aljam/nixlab/pull/919) converted the OpenCode secrets in `opencode-secret.nix` to `mkSecret`. They still use mode `0400` and owner `aljam`, so the table above is unchanged. The mail secrets `smtp_relay_password` and `mail_password_aljam` and their allowlist entries were removed by merged [#933](https://github.com/aljam/nixlab/pull/933).
- Rotation intervals are not recorded anywhere in the repository. This is an open gap ([KG-08](KNOWN-GAPS.md#kg-08-no-secret-rotation-schedule-or-inventory-of-record)). The inventory above is derived from the code, not from an operational record.

## Enforcement

| Layer | What it checks | Where it runs |
|---|---|---|
| NixOS assertions | Every secret has explicit `sopsFile`, `owner`, `group`, mode `0400`; files live under `secrets/` and end in `.yaml`; the file is in `sopsApprovedFiles` and the evaluated host is on its approved list; root-owned secrets are allowlisted; owners and groups are declared; non-root secrets declare `restartUnits` or an exemption; expected owners | Every host evaluation. `modules/features/sops.nix`, `modules/features/security-policy.nix` |
| `scripts/check-sops-recipients.py` | `.sops.yaml` recipients match the model, every recipient resolves, and the age recipients inside each encrypted file match. Does not decrypt | `security.yml` |
| `scripts/check-sops-file-consistency.py` | Files, creation rules and `sopsApprovedFiles` agree. Needs PyYAML | `security.yml` |
| `scripts/check-sops-usage.py` | Every secret file or entry is referenced by Nix or marked operator-managed | `security.yml` |
| `scripts/check-sops-host-usage.py` | Files under `hosts/<host>/` only reference secret files authorized for that host | `security.yml` |
| Inline step in `security.yml` | Explicit creation rule per file, no broad fallback regex | `security.yml` |
| `scripts/check-ssh-key-comments.py` | Authorized SSH keys carry a descriptive comment | `security.yml` |
| `sops-recovery` check and drill | Keyless recovery drill for `r730xd` ([Recovery drill](#recovery-drill)) | `security.yml`, `nix flake check` |
| `gitleaks` | Secret patterns in the tree | `security.yml` |

Policy is defined in three places that must be kept in sync by hand: `.sops.yaml`, `sopsApprovedFiles` in `modules/features/sops.nix`, and `scripts/sops_policy.py`. A mismatch fails the consistency scripts ([KG-13](KNOWN-GAPS.md#kg-13-sops-policy-is-defined-in-three-places)).

None of these checks verifies that a secret value is correct, strong or current, and none of them decrypts anything in CI.

## Add a secret

Prerequisites: `sops` and an age identity that is a recipient of the target file. Choose the narrowest file that already has the right recipients before creating a new one.

1. Pick or create the file. A new file needs a creation rule in `.sops.yaml` with the exact path regex and only the intended recipients, an entry in `sopsApprovedFiles` (`modules/features/sops.nix`), and the same entry in `scripts/sops_policy.py`.
2. Edit the encrypted file in place with `sops` so that the plaintext only exists in the editor buffer:

   ```bash
   sops secrets/<file>.yaml
   ```

3. Declare the secret in the consuming module with `mkSecret`, a service-scoped `owner` and `group`, and `restartUnits` for the consumer ([Modules](MODULES.md#usage-examples)). If the consumer is a fixed service, add it to `roles.security.sopsExpectedOwners` in `security-policy.nix`.
4. For a root-owned secret, add an allowlist entry and document the reason ([Root-owned secrets](#root-owned-secrets)).
5. Validate. These commands do not decrypt:

   ```bash
   python3 scripts/check-sops-recipients.py
   python3 scripts/check-sops-file-consistency.py   # needs PyYAML
   python3 scripts/check-sops-usage.py
   python3 scripts/check-sops-host-usage.py
   nix build .#nixosConfigurations.<host>.config.system.build.toplevel --no-link
   ```

6. Commit only the encrypted file and the code. Review the diff for plaintext before pushing.

## Add a host recipient

Use this when a new host needs to decrypt an existing file, or when a new host joins ([Flake architecture](FLAKE.md#how-to-add-things-safely)).

1. Obtain the host's age public key from its SSH Ed25519 host key. Run this on the host or against its public key file:

   ```bash
   ssh-keyscan -t ed25519 <host> 2>/dev/null | ssh-to-age
   ```

   The flake has no dev shell ([Getting started](GETTING-STARTED.md)). Provide `sops`, `age` and `ssh-to-age` yourself, for example with `nix shell nixpkgs#sops nixpkgs#age nixpkgs#ssh-to-age`.
2. Add the public key under `keys:` in `.sops.yaml` with a YAML anchor and a descriptive name, then add that anchor to the `key_groups` of every creation rule the host must read. Public keys may appear in Git.
3. Add the host to `sopsApprovedFiles` in `modules/features/sops.nix` and to the matching list in `scripts/sops_policy.py`.
4. Re-encrypt each affected file for the new recipient set. This rewrites the encrypted file but does not print values:

   ```bash
   sops updatekeys secrets/<file>.yaml
   ```

5. Verify as an authorized recipient that the file still decrypts, without printing it:

   ```bash
   sops -d secrets/<file>.yaml >/dev/null && echo ok
   ```

6. Run the checks from [Add a secret](#add-a-secret), then deploy the host and confirm the service starts.

To remove a host, delete its recipient from the rules and `sopsApprovedFiles`, run `sops updatekeys`, and then rotate every secret in the affected files because the removed host held a copy ([Rotate a secret](#rotate-a-secret)).

## Rotate a secret

Rotation is per credential and per consumer. Re-encrypting does not rotate: the value must change at its source.

1. Generate the new credential at the provider (database role, API token, application admin, and so on).
2. Update the value with `sops secrets/<file>.yaml`.
3. Deploy only the affected host ([Deployment](DEPLOYMENT.md)). Secrets with `restartUnits` restart their consumers automatically. For secrets without `restartUnits`, restart the consumer manually.
4. Verify the consumer is healthy and that old credentials no longer work.
5. Revoke the old credential at the provider.
6. Record the rotation date wherever you track it. The repository has no such record ([KG-08](KNOWN-GAPS.md#kg-08-no-secret-rotation-schedule-or-inventory-of-record)).

Credential-specific procedures that exist:

| Credential | Procedure |
|---|---|
| PeerTube database password | [`security/rotate-peertube-db-password.md`](security/rotate-peertube-db-password.md), [`runbooks/peertube-postgresql-password.md`](runbooks/peertube-postgresql-password.md) |
| Matrix reCAPTCHA keys | [`runbooks/matrix-recaptcha-key-rotation.md`](runbooks/matrix-recaptcha-key-rotation.md) |
| OpenCode credentials | [`secrets/opencode-perplexity.md`](secrets/opencode-perplexity.md) |
| Any SOPS secret | [`runbooks/sops-secret-compromise.md`](runbooks/sops-secret-compromise.md) |

## Change recipients

After changing a creation rule in `.sops.yaml`:

```bash
sops updatekeys secrets/<file>.yaml
sops -d secrets/<file>.yaml >/dev/null && echo ok
python3 scripts/check-sops-recipients.py
```

Only rebuild hosts that should retain access to that file. A host that was removed from a rule keeps the previous ciphertext it has already deployed. Rotation is required to revoke access in practice.

## Recipient audit

Run quarterly, and after any recipient change. The scripts are static: they read `.sops.yaml`, the recipient metadata embedded in each encrypted file, and the Nix sources. None of them decrypts a secret. CI runs the same scripts in `security.yml` ([Testing and CI](TESTING-AND-CI.md#github-workflows)).

```bash
python3 -m pip install --require-hashes -r requirements-security.txt   # PyYAML only; use a virtual environment
python3 scripts/check-sops-recipients.py          # recipients in .sops.yaml match each file's embedded age recipients
python3 scripts/check-sops-file-consistency.py    # files, creation rules and host policy agree
python3 scripts/check-sops-usage.py               # every secret file is referenced by Nix or marked operator-managed
python3 scripts/check-sops-host-usage.py          # hosts consume only files they are authorised for
```

Then review by hand:

- Every recipient still belongs to a host or operator that exists. Remove retired hosts and replaced keys.
- Each file lists only the hosts that declare one of its secrets ([KG-09](KNOWN-GAPS.md#kg-09-sops-recipients-broader-than-declared-consumers)).
- Allow-listed root-owned secrets still have a consumer ([KG-35](KNOWN-GAPS.md#kg-35-allow-listed-root-secrets-without-declarations)).
- Rotation dates are recorded wherever you track them ([KG-08](KNOWN-GAPS.md#kg-08-no-secret-rotation-schedule-or-inventory-of-record)).

## Replace or rebuild a host

- `sops-nix` derives the host's age identity from its SSH Ed25519 host key. If the key is preserved across a rebuild, decryption keeps working.
- If the key is regenerated, the host cannot decrypt. Update its recipient in `.sops.yaml`, run `sops updatekeys` on every file it reads, commit and deploy again.
- If the old key may be compromised, treat the host as exposed and rotate every secret it can decrypt ([Suspected exposure](#suspected-exposure)).
- Before relying on a rebuilt host, run the [recovery drill](#recovery-drill) with `--decrypt` from a trusted machine.

## Recovery drill

```bash
bash scripts/sops-recovery-drill.sh --host r730xd          # keyless policy drill
bash scripts/sops-recovery-drill.sh --all                  # keyless drill for every host
bash scripts/sops-recovery-drill.sh --host r730xd --decrypt # attempts real decryption
```

The first two forms validate the policy and print the recovery checklist. They do not decrypt. `--decrypt` attempts to decrypt every file the host may read with your local identity and requires authorization. Run it only from a trusted administrative machine, and do not redirect its output into logs that are retained. CI runs the keyless form for `r730xd`. Details: [Recovery](RECOVERY.md) and [`audits/sops-recovery-readiness.md`](audits/sops-recovery-readiness.md).

## Suspected exposure

If a secret value, a decrypted file or an age or SSH private key may have been exposed, follow [`runbooks/sops-secret-compromise.md`](runbooks/sops-secret-compromise.md) for the full playbook. Compromise of a host is handled by [`runbooks/host-compromise-recovery.md`](runbooks/host-compromise-recovery.md). Summary:

1. Assume the value is compromised. Do not copy it anywhere further.
2. Revoke or rotate it at its source first. Re-encrypting alone does nothing for an exposed value.
3. Rotate every other secret in the same SOPS file if the exposure was of a private key or of the whole file.
4. Remove the value from Git history only after rotation, and do not rely on history rewriting as mitigation.
5. Collect evidence (journal, audit records, Git history) before cleaning up.
6. Verify that the new value works and the old one does not.

## Root-owned secrets

A secret may be owned by `root` only if it is listed in `roles.security.sopsAllowedRootSecrets` (`modules/roles/common.nix`). Current entries:

| Secret | Declared by | Status |
|---|---|---|
| `nas-credentials` | `nas-mount.nix` | Used by the CIFS mount. Root is needed because the mount runs before a service identity exists |
| `livekit-jwt-env` | `matrix-rtc.nix` | Environment file for the LiveKit containers |
| `livekit-as-token`, `livekit-hs-token` | `matrix-rtc.nix` | Application service tokens for lk-jwt-service. Rendered into the Synapse registration file and the container environment through `sops.templates` |
| `icecast_admin_password`, `icecast_source_password` | `radio.nix` | Declared with owner `icecast` in `radio.nix`, so the allowlist entries are not needed for them |
| `icecast_relay_password` | nowhere | Allowlisted but not declared by any module |

Detailed policy: [`security/sops-root-owned-secrets.md`](security/sops-root-owned-secrets.md). [`sops-root-secrets.md`](sops-root-secrets.md) duplicates it with a placeholder table. Prefer the `security/` page ([KG-14](KNOWN-GAPS.md#kg-14-duplicated-documentation-and-stale-examples)).

## Observations

| Observation | Impact |
|---|---|
| `r820` is a recipient of `common`, `backups`, `matrix`, `vaultwarden`, `monitoring` and `acme`, but declares only `aljam_password` and `restic-backup-password` | Compromise of `r820` exposes secrets for Matrix, Vaultwarden and monitoring that it does not use. A least-privilege gap ([KG-09](KNOWN-GAPS.md#kg-09-sops-recipients-broader-than-declared-consumers)) |
| `r730` is a recipient of `monitoring` but declares no secret from it | Same |
| `common.yaml` is decryptable by every host and holds the Perplexity, GitHub and Inkling credentials | Servers can decrypt desktop-user credentials, and desktops can decrypt the Inkling server key. A split would reduce exposure |
| `acme.yaml` has no active consumer | Either remove the recipients or document a planned consumer |
| Stale entries for Qwen and mail may remain inside the encrypted files | Cannot be verified without decrypting. Owner follow-up after merged [#933](https://github.com/aljam/nixlab/pull/933) and [#921](https://github.com/aljam/nixlab/pull/921) and [#922](https://github.com/aljam/nixlab/pull/922) and [#935](https://github.com/aljam/nixlab/pull/935): [Pending changes](PENDING-CHANGES.md#stale-encrypted-secrets) |
| No rotation record or schedule | [KG-08](KNOWN-GAPS.md#kg-08-no-secret-rotation-schedule-or-inventory-of-record) |
| Three copies of the SOPS policy | [KG-13](KNOWN-GAPS.md#kg-13-sops-policy-is-defined-in-three-places) |
| The Inkling API key travels over plain HTTP between the desktops, pfSense and r730 | [Networking](NETWORKING.md#direct-exposure-exceptions) |
