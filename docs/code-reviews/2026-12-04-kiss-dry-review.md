# KISS and DRY refactor review, 2026-12-04

Review order: security, then KISS, then DRY. This document is the findings backlog for the review and is written before any code change, as `AGENTS.md` requires. It complements the [2026-12-04 security review](https://github.com/Aljam/nixlab/pull/914) (findings F1 to F11), which is not repeated here; this document only references those IDs.

- Revision reviewed: `b225d3135c9e96b44593b5ff83bd9beb8dba34d5` (`main` at the start of the review). Pull requests were branched from `a7603b6`, which only differs by two workflow lines (#913).
- Method: read the flake, roles, hosts, shared modules, CI workflows, and scripts; evaluated every host; compared evaluated output before and after each change; ran the repository checks that work without KVM.
- No secret file, `.sops.yaml`, or decrypted value was read, copied, or printed.

## Inventory

| Area | Contents |
| --- | --- |
| Flake | One `flake.nix`: inputs (nixpkgs, home-manager, sops-nix, and others), `mkHost`, apps `deploy`, `deploy-plan`, `deploy-status`, `checks.x86_64-linux.*` (59 evaluated), `packages` for VM isolation tests |
| Hosts | `navi`, `oryx` (desktops, role `desktop-node`, firewall backend iptables); `r730`, `r730xd`, `r820` (servers, role `server-core`, nftables) |
| Roles | `common`, `desktop-node`, `server-core`, `media-node` plus `ai-node` and `mail-node` (kept on purpose, see deferred items) |
| Modules | 78 Nix files under `modules/features/` (Prometheus, Grafana, Loki, HAProxy backends, sops, restic, postgres, matrix, peertube, servarr, radio, and others) |
| Secrets | sops-nix through the shared `mkSecret` helper (`modules/features/sops.nix`); secret files live in `secrets/` and were not read |
| Networking | Fleet addresses in `modules/features/networking-options.nix`; `reverse-proxy-backends.nix` generates source-scoped `extraInputRules` for HAProxy, Prometheus and smartctl scrapes; internal-only port list in the same file |
| CI | `ci.yml`, `vm-tests.yml`, `security.yml`, `edge-security.yml`, `image-security.yml`, `vulnerability-scanning.yml`, `cachix-hygiene.yml`, `cache-warm.yml`, `dependency-triage.yml`, `updates.yml`, `flakehub-publish-rolling.yml` |
| Scripts | `scripts/cachix-hygiene.sh`, `check-public-endpoints.sh`, `deploy-postgres-cert.sh`, `sops-recovery-drill.sh`, `tests/fixtures/deploy/run.sh` |
| Docs | `docs/*.md`, `docs/code-reviews/` |

## Baseline validation on `main`

| Check | Result |
| --- | --- |
| `nix fmt -- --ci` | 0 files would change |
| `nix flake check --no-build` | passes (59 checks evaluated); needs the missing `pulsemeeter` lock nodes resolved locally, see R-S1 |
| `nix build .#checks.x86_64-linux.{deploy-guard,deploy-behavior}` | pass |
| `statix check` | 233 warning lines already present (assignment better written with `inherit`, empty pattern, repeated keys); style only, deliberately not changed |
| `shellcheck` on the 5 tracked `*.sh` files | 2 style notes (legacy backticks in `scripts/cachix-hygiene.sh:79,84`); no errors |
| NixOS VM tests (`runNixOSTest`) | cannot run in the review environment (no KVM); listed as required human or CI validation |

## Findings backlog

Ordered by severity and priority. "PR" is the draft pull request that addresses the finding, if any.

| ID | Category | Severity | Summary | PR |
| --- | --- | --- | --- | --- |
| R-S1 | security | MEDIUM | `flake.lock` lacks the `pulsemeeter` input; third-party input unpinned and FlakeHub publish fails | #917 closed by the owner; lock refreshed in #916; owner is investigating (see R-S1) |
| R-S2 | security | MEDIUM | `extraInputRules` are ignored on the iptables desktops | #931 |
| R-S3 | security | MEDIUM (latent) | `host-baseline` control is not deployed and its script is broken | #927 (fix), #928 (enable on servers), #939 (journal threshold), #940 (register the VM test) |
| R-S4 | security | LOW | `updates.yml` cannot open its pull request; lock refresh is manual | none (repository setting, owner is changing it) |
| R-S5 | security | LOW (latent) | Invalid `\\` line continuations, invalid metric format and `*min` delays in `restic-replication.nix` | #929 |
| R-S6 | security | LOW | Inkling inference service does not use the shared systemd baseline | #925 |
| R-S7 | security | INFO | Unpinned third-party tooling in disabled OpenCode and Qwen configuration | #921, #922 (Qwen removed) |
| R-D1 | DRY | LOW | The deploy guard is repeated in three apps | #918 |
| R-D2 | DRY | LOW | `opencode-secret.nix` repeats one secret block three times and bypasses `mkSecret` | #919 |
| R-K1 | KISS | INFO | Unreferenced modules and tests | #933, #934, #935, #936, #937, #938 (owner decisions below) |
| R-K2 | KISS | LOW | `deploy-status` is dead and broken | #926 (removes the app) |
| R-D3 | DRY | LOW | Six identical host blocks in `ssh-agent.nix` | #923 |
| R-D4 | DRY | INFO | 19 restore-drill tests share scaffolding | none (do not abstract) |
| R-D5 | DRY | INFO | Repeated restic `repository` and `randomizedDelay` values | none (not worth an option) |

### R-S1: unpinned `pulsemeeter` flake input (MEDIUM)

- Files: `flake.nix:68-71` (input), `flake.lock` (no `pulsemeeter` node), `users/aljam/modules/desktop/pulsemeeter.nix:8` (consumer), `modules/features/automatic-updates.nix:15` (`flake = "github:Aljam/nixlab"`).
- Current behavior: #892 added the input and not the lock entries. `nix flake metadata --no-update-lock-file` fails with "requires lock file changes", so the FlakeHub publish workflow has failed on every push to `main` since f3facf2. Any evaluation without that flag resolves the input to upstream `main` at that moment.
- Proposed change: add only the missing lock nodes (`nix flake lock`; 55 insertions, 0 deletions). This is an exception to the `AGENTS.md` rule against touching lock files and needs explicit approval.
- Risk and rollback: low; revert the commit. The pin equals the current upstream `HEAD` (`ae23c79`).
- Validation: `nix flake metadata --no-update-lock-file`; `nix flake check --no-build --no-update-lock-file`; compare `nix eval --raw .#nixosConfigurations.<host>.config.system.build.toplevel.drvPath` for `navi`, `oryx`, `r730xd`.
- Outcome: the owner merged #916 (manual lock refresh) and closed #917. #916 was branched before #892 and does not contain the `pulsemeeter` nodes, so `main`'s `flake.lock` still has none (`git show origin/main:flake.lock | grep -c pulsemeeter` prints 0) and every `nix` command without `--no-update-lock-file` adds them back. The owner will look into it. The finding is still open.

### R-S2: `extraInputRules` are ignored on the desktops (MEDIUM), pull request #931

- Files: `hosts/navi/configuration.nix` and `hosts/oryx/configuration.nix` (hardcoded `ip saddr 192.168.1.2 tcp dport 9100 accept`); `modules/roles/desktop-node.nix` imported `modules/features/reverse-proxy-backends.nix`, which generated the same rule again; `tests/nftables-input-rules.nix` check 5 was satisfied by those rules.
- Behavior: `networking.nftables.enable = false` and `networking.firewall.backend = "iptables"` on `navi` and `oryx`. In nixpkgs `extraInputRules` is only used by `firewall-nftables.nix`, so every rule above was ignored. The owner confirmed that desktops should stay off nftables.
- Correction to the first draft of this finding: the draft concluded that Prometheus cannot reach the desktop exporters. That was wrong. Prometheus scrapes the desktops over Tailscale (`docs/monitoring-tailscale-nat.md`), and tailscaled accepts traffic arriving on `tailscale0` itself ([Tailscale netfilter modes](https://tailscale.com/docs/reference/netfilter-modes)), so scraping does not depend on the NixOS firewall. Port 9100 is not opened on any other interface.
- Change (#931): remove the two host blocks and the `reverse-proxy-backends.nix` import from the desktop role, apply the nftables-only checks in `tests/nftables-input-rules.nix` to nftables hosts only, and fail the test when a non-nftables host sets `extraInputRules`. The toplevel derivations of all five hosts are identical before and after.
- Still to confirm on a desktop: `sudo iptables -S ts-input` shows the `tailscale0` accept rule and the Prometheus `node` targets for `navi` and `oryx` stay up.

### R-S3: `host-baseline` is not deployed and its script is broken (MEDIUM, latent), pull requests #927 and #928

- Files: `modules/features/host-baseline.nix`; `modules/features/prometheus/rules/host-baseline-rules.yml`; `docs/HOSTS.md` ("Active observability control"); `tests/host-baseline.nix` was not registered in `flake.nix` and did not evaluate.
- Behavior: no host imported the module, so the alerts built on its metrics could never fire. The script had these defects: `\\` line continuations that make `bash -n` fail; `journalctl --disk-usage` output used as a number; `systemctl --user --failed` run as a service user without a user manager; the audit directory `/var/lib/audit` instead of `/var/log/audit`; and a service user that cannot run `ausearch` or `sshd -T`.
- Change: #927 fixes the script, runs it as root with the existing sandbox, and drops the failed-user-units metric and its alert; #928 (stacked on #927) imports the module in `modules/roles/server-core.nix` and enables it on r730, r730xd and r820.
- Found by running the VM test: newer OpenSSH prints `sshd -T` keywords in mixed case (`PermitRootLogin no`), so the case-sensitive match in the script reported `ssh_hardening_ok 0` on a hardened host and `SshHardeningRegression` would have fired permanently. #927 now matches case-insensitively (second commit).
- Alert noise: `JournalUsageHigh` alerted at 1 GiB while journald allows 2G. The owner chose 2 GiB; #939 (stacked on #927) sets the `journalUsageLimitBytes` default to 2 GiB and makes the rule use the existing `journal_usage_exceeded` metric, so the threshold lives in one place.
- Sanity check: the owner asked for `tests/host-baseline.nix` to be wired up. #940 (stacked on #927) imports the missing `systemd-hardening.nix` option module, starts the oneshot explicitly (the timer first fires two minutes after boot), asserts the ssh metric, and registers `checks.<system>.host-baseline`. It passed in a local VM run with software emulation. `security.yml` runs a full flake check on every pull request, so the runner now builds this VM test and needs KVM.
- No audit rules exist, so the privileged and identity event metrics will be 0.

### R-S4: weekly lock update cannot open its pull request (LOW)

- File: `.github/workflows/updates.yml`. The workflow already declares `permissions: contents: write, pull-requests: write`.
- Behavior: the five most recent scheduled runs (2026-11-02, 11-09, 11-16, 11-23, 11-30) all failed. The logs of the 11-02, 11-16 and 11-30 runs end with "GitHub Actions is not permitted to create or approve pull requests (createPullRequest)". The repository setting read through the API shows `can_approve_pull_request_reviews: false` and `default_workflow_permissions: read`. The fleet therefore only gets lock refreshes manually (#916). The owner will change the setting and asked where it is; the path is in the next bullet.
- Fix (owner, repository settings): Settings, Actions, General, Workflow permissions, tick "Allow GitHub Actions to create and approve pull requests". The workflow-level `permissions` block already grants what the job needs, so the read default can stay. Alternative: give the workflow a PAT or GitHub App token. Note that pull requests opened with `GITHUB_TOKEN` do not start other workflows, so CI will not run on the update pull request until it is closed and reopened or a PAT/App token is used.
- Validation: `gh run list --workflow=updates.yml` after the next scheduled run, or run the workflow once by hand.

### R-S5: invalid script text in `restic-replication.nix` (LOW, latent), pull request #929

- File: `modules/features/restic-replication.nix`. The module is not imported by any host.
- Behavior: `\\` continuations (the rendered script fails the build-time shellcheck, SC2215); metric values written in quotes (rejected by `promtool check metrics`); the copy job and the restore test wrote the same metric names with the same `job` label into two files; `awk` missing from `runtimeInputs`; `*min` timer delays (security review F9).
- Owner decision: there is no destination server yet, so replication stays a to-do and the module stays disabled; #929 only fixes the script text.
- Change: fix the five items and give the restore test its own metric prefix, as `restic-backup.nix` does. Verified with real restic 0.20.0 repositories in a sandbox. The module stays disabled; enabling it needs an approved destination repository and credentials, which are not in the repository.
- Also noted: `tests/restic-replication.nix` builds a `runCommand` that never evaluates its `checks` list, so it enforces nothing.
- `deploy-status` is covered by R-K2.

### R-S6: Inkling service hardening (LOW), pull request #925

- File: `modules/features/inkling-inference.nix`. Correction to the first draft: the unit already set `NoNewPrivileges`, `PrivateTmp`, `ProtectSystem = "strict"`, `ProtectHome` and `DeviceAllow`; it did not use the shared systemd baseline.
- Change: add the unit to `roles.security.systemdHardenedServices`, remove the options that duplicated the baseline, keep `PrivateDevices = false` and `ProcSubset = "all"` for NVML, and add `CapabilityBoundingSet`, `RestrictNamespaces`, `RestrictAddressFamilies` and `SystemCallArchitectures`. `MemoryDenyWriteExecute`, `SystemCallFilter` and `PrivateUsers` are deliberately not set because they commonly break CUDA.
- Not validated: GPU start-up. After deploying, check `systemctl status inkling-inference`, the journal, `nvidia-smi`, the `/health` endpoint and `systemd-analyze security inkling-inference` on r730.

### R-S7: unpinned third-party tooling (INFO), pull requests #921 and #922

- The Qwen provider and Qwen Code wrapper pulled `ghcr.io/github/github-mcp-server` without a tag. The owner no longer uses Qwen, so #921 removes the disabled `qwen-inference.nix` module on r730 and #922 removes `users/aljam/modules/core/qwen.nix` and the `qwen-local` OpenCode provider. Follow-ups for the owner: remove the Qwen key entry from `secrets/common.yaml` with `sops` (not touched here), the leftover `~/.qwen/` directory on the desktops, and the model file under `/var/lib/qwen-inference/` on r730.
- Still open: `users/aljam/modules/core/opencode.nix` starts an MCP server with `npx`, and `users/aljam/modules/core/ssh-agent.nix` sets `addKeysToAgent` with no key lifetime. Low impact; left as is.

### R-D1: duplicated deploy guard (LOW), pull request #918

- Files (before): `flake.nix:256-297`, `299-343`, `345-421`; each repeated the same 31-line guard.
- Change: one `deployPreflight` string used by all three. Rendered scripts are byte-identical (same store paths).
- Rollback: revert the commit.

### R-D2: repeated secret block in `opencode-secret.nix` (LOW), pull request #919

- File (before): `modules/features/opencode-secret.nix:16-44`; three copies of one block, bypassing `mkSecret`.
- Change: `lib.genAttrs` plus `mkSecret`. `config.sops.secrets` and the toplevel derivation are unchanged on `navi`, `oryx` and `r730xd`.
- Rollback: revert the commit.

### R-K1: unreferenced files (INFO), audit

Method: starting from `flake.nix` and every `hosts/*/configuration.nix`, follow each relative path that appears in a non-comment line of a `.nix` file; list the `.nix` files that are never reached. 182 files, 20 not reached. A check that the tests are not registered in `flake.nix`, CI, scripts or docs was run for each test. Nothing was deleted. Deprecated or forgotten is the owner's call; the evidence for each is below.

Owner decisions and pull requests (all drafts, each branched from `main`):

| Item | Owner decision | PR |
| --- | --- | --- |
| `modules/roles/mail-node.nix` | Deprecated: the ISP does not allow SMTP. The role also used `mailserver.*` options from a flake input that does not exist. | #933 |
| `modules/roles/ai-node.nix` | Deprecated: that behavior now lives in the Inkling inference modules on r730. | #933 |
| `modules/features/nix-builder.nix` and every mention of a remote builder | Not needed; the owner never got it working. #934 also removes the "remote builder" role from the r730 row in `docs/NETWORKING.md`. | #934 |
| `modules/features/pgadmin.nix` | Not needed: public access is disabled and it is not used locally. | #935 |
| `desktop-sync-monitoring.nix`, `nix-hygiene.nix`, `pawtunes.nix`, `reboot-required.nix`, `tests/reboot-required.nix` | Not needed or deprecated. `nix-hygiene.nix` duplicated `modules/features/nix-gc/` and both set `nix.gc`. | #936 |
| `modules/features/grafana/haproxy.nix`, `assets/haproxy.json`, `tests/haproxy-observability.nix` | HAProxy runs on pfSense, so the unprovisioned dashboard module is safe to remove. | #937 |
| `tests/loki-firewall.nix`, `tests/postgres-dump-verification-script.nix`, `tests/postgres-dump-verification.nix` | Superseded by the regression check in #915, a duplicate, and a `test -f` smoke test already covered in purpose by the registered `postgresql-restore-drill`. | #938 (merge after #915) |
| `tests/host-baseline.nix` | Wire it up as a sanity check. | #940 |

Left alone and not mentioned by the owner: `modules/features/restic-replication.nix` (to-do, see R-S5), `tests/audit-runtime-validation.nix` (VM test of the audit module, unregistered), `users/aljam/modules/desktop/fish.nix` and `users/aljam/modules/desktop/hyprland-rice.nix` (unreferenced).

Kept on purpose: the Prometheus scrape job `haproxy` (192.168.1.1:8404, set in `hosts/r730xd`) and `modules/features/prometheus/rules/haproxy-rules.yml` (5 alerts) are live monitoring of pfSense's HAProxy and are unrelated to the dashboard module removed in #937. The owner confirmed this monitoring is sound.

#935 (pgAdmin) cannot pass CI yet: `scripts/check-sops-usage.py` fails because `pgadmin.nix` was the only module that named `secrets/database.yaml`, so after the removal the encrypted file is unreferenced. It needs the owner to delete that file and its `.sops.yaml` rule (after checking it holds nothing else), plus the entries for it in `scripts/sops_policy.py` and `modules/features/sops.nix`. No pull request touches secrets.

Follow-ups for the owner after merging (secrets are not touched by any pull request): remove `smtp_relay_password` and `mail_password_aljam` (#933) and `pgadmin_password` in `secrets/database.yaml` (#935) with `sops`, update `docs/SECRETS.md`, `docs/runbooks/sops-secret-compromise.md` and the comment at `.sops.yaml:30`, and delete leftover state such as `/var/lib/pawtunes` and Syncthing state on the desktops.

### R-K2: `deploy-status` is dead and broken (LOW), pull request #926

- File: `flake.nix`. The script did not build (`syntax error near unexpected token fi`), read unset variables, compared numbers with `>` inside `[[ ]]`, and used `\\`. This is F6 of the security review.
- Owner decision: remove it. #926 (stacked on #918, retitled) first rewrote the loop so it built, then removes the app from `flake.nix` and from `README.md`, `docs/DEPLOYMENT.md` and `docs/FLAKE.md`. The deploy key's forced command (`deploy-rebuild-ssh`) only allows `deploy-rebuild switch <40-hex>`, so the app could never report status against real hosts; the Grafana drift and freshness panels already show revision status. `nix eval .#apps` now lists `deploy` and `deploy-plan`, and the flake has 58 checks instead of 59.

### R-D3: repeated host blocks in `ssh-agent.nix` (LOW), pull request #923

- File: `users/aljam/modules/core/ssh-agent.nix`; six blocks with the same options. Change: a local `mkHost` helper. The rendered `.ssh/config` is byte-identical for `navi` and `oryx`, and the toplevel derivations are unchanged.

### R-D4: restore-drill tests (INFO)

- `tests/*-restore-drill.nix` (19 files) share scaffolding, but ports, API calls, ownership and directory layouts differ in ways that matter, and the VM tests cannot run without KVM. A shared builder would be more complex than the duplication. Not changed.

### R-D5: repeated restic values (INFO)

- `hosts/r730xd/configuration.nix:129-150` repeats `repository` and `randomizedDelay` four times; the same repository path appears in `modules/features/postgres.nix:198` and `modules/roles/desktop-node.nix:60`. They are host-specific values that may diverge; a new option would add a layer. Not changed.

## Pull requests from this review

All were opened as drafts. The original run limit of five pull requests was exceeded at the owner's explicit request.

Status on 2026-12-04, after the owner's go-ahead, merged with squash into `main`: first the changes that leave every host build unchanged, in the order #918, #919, #923, #931, #921, #934, #936, #937, #915, #938, #929, #933, #926 and this document (#920); then the host-baseline stack in the order #927, #939, #940, #928. #926 needed one conflict resolution after #918 was squash-merged (its branch kept its own `flake.nix`); the result differs from `main` only by the deploy-status removal. The stacked pull requests were retargeted to `main` by hand after #927 merged, because the repository does not delete merged branches; each squash commit contains only that pull request's own files. With #928 merged, `nixlab-host-baseline` is enabled on r730, r730xd and r820 and takes effect at the next deployment or the 04:00 automatic upgrade. Still open: #922 and #925, which change what hosts run and wait for validation on the hosts, and #935, which is held (see R-K1).

| PR | Branch | Concern |
| --- | --- | --- |
| #918 | `refactor/deploy-preflight` | R-D1 |
| #919 | `refactor/opencode-secret-mksecret` | R-D2 |
| #920 | `docs/kiss-dry-review-2026-12-04` | this document |
| #921 | `simplify/remove-qwen-inference` | R-S7, server side |
| #922 | `simplify/remove-qwen-desktop` | R-S7, desktop side |
| #923 | `refactor/ssh-agent-host-helper` | R-D3 |
| #925 | `security/inkling-systemd` | R-S6 |
| #926 | `simplify/deploy-status` | R-K2 (stacked on #918) |
| #927 | `security/host-baseline-fix` | R-S3, script fix |
| #928 | `security/host-baseline-enable` | R-S3, enable on servers (stacked on #927) |
| #929 | `security/restic-replication-fix` | R-S5 |
| #931 | `security/desktop-firewall` | R-S2 |
| #933 | `simplify/remove-mail-node` | R-K1, mail-node and ai-node roles |
| #934 | `simplify/remove-nix-builder` | R-K1, nix-builder and remote builder mentions |
| #935 | `simplify/remove-pgadmin` | R-K1, pgAdmin |
| #936 | `simplify/remove-unused-features` | R-K1, four unreferenced feature modules |
| #937 | `simplify/remove-haproxy-dashboard` | R-K1, unprovisioned HAProxy dashboard module |
| #938 | `simplify/remove-redundant-tests` | R-K1, three redundant tests |
| #939 | `simplify/journal-alert-threshold` | R-S3, 2 GiB threshold (stacked on #927) |
| #940 | `simplify/host-baseline-vm-check` | R-S3, register the VM test (stacked on #927) |

#917 (R-S1) was closed by the owner, and #924 was closed because of a wrong branch prefix.

## Decisions from the owner

- R-S1: the owner will look into the lock file.
- R-S2: desktops stay on the iptables backend; nftables is not wanted there. The optional iptables rule for the Prometheus scrape was not added: 192.168.1.2 (r730xd, Prometheus) is on a different subnet from the desktops (192.168.2.252 and 192.168.2.253), and the scrape arrives over Tailscale on `tailscale0`, which tailscaled accepts itself, so a `-s 192.168.1.2` rule could never match. It can be added if the owner names the source address.
- R-S3: fix the module and import it (#927, #928); wire the VM test as a sanity check (#940); use 2 GiB for the journal alert (#939).
- R-S4: the owner will change the repository permission.
- R-S5: fix the bug (#929). There is no destination server yet; replication stays a to-do and the module stays disabled.
- R-S6: add the systemd hardening (#925).
- R-S7: remove Qwen; Inkling is the inference model in use (#921, #922).
- R-D1, R-D2, R-D3: implement (#918, #919, #923).
- R-K1: remove the deprecated roles, modules and tests and every mention of the remote builder (#933 to #938), keep the HAProxy scrape job and alerts, remove the postgres dump test because `postgresql-restore-drill` covers it (#938), and wire the host-baseline test (#940).
- R-K2: remove `deploy-status` (#926).

## Assumptions to confirm

1. `flake.lock` on `main` still needs the `pulsemeeter` nodes (R-S1).
2. The `node` scrape of `navi` and `oryx` over Tailscale works today and stays on `tailscale0` (R-S2).
3. Running `nixlab-host-baseline` as root on the three servers is acceptable (R-S3).
4. The Inkling service still starts on r730 with the shared systemd baseline (R-S6; GPU start-up is unvalidated).
