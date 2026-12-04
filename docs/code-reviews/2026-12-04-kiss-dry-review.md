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
| R-S1 | security | MEDIUM | `flake.lock` lacks the `pulsemeeter` input; third-party input unpinned and FlakeHub publish fails | #917 |
| R-S2 | security | MEDIUM | Desktop firewall rules in `extraInputRules` are inert on the iptables backend | none (needs decision) |
| R-S3 | security | MEDIUM (latent) | `host-baseline` control is not deployed and its script is broken | none (needs decision) |
| R-S4 | security | LOW | `updates.yml` cannot open its pull request; lock refresh is manual | none (repo setting) |
| R-S5 | security | LOW (latent) | Invalid `\\` line continuations in `restic-replication.nix` and `deploy-status` | none (modules not in use) |
| R-S6 | security | LOW | Inkling inference service has only basic systemd hardening | none (cannot validate) |
| R-S7 | security | INFO | Unpinned third-party tooling in disabled OpenCode and Qwen configuration | none |
| R-D1 | DRY | LOW | The deploy guard is repeated in three apps | #918 |
| R-D2 | DRY | LOW | `opencode-secret.nix` repeats one secret block three times and bypasses `mkSecret` | #919 |
| R-K1 | KISS | INFO | Unreferenced modules and tests | none (owner intent) |
| R-K2 | KISS | LOW | `deploy-status` is dead and broken | none (see F6) |
| R-D3 | DRY | LOW | Six identical host blocks in `ssh-agent.nix` | none (ready for next run) |
| R-D4 | DRY | INFO | 19 restore-drill tests share scaffolding | none (do not abstract) |
| R-D5 | DRY | INFO | Repeated restic `repository` and `randomizedDelay` values | none (not worth an option) |

### R-S1: unpinned `pulsemeeter` flake input (MEDIUM)

- Files: `flake.nix:68-71` (input), `flake.lock` (no `pulsemeeter` node), `users/aljam/modules/desktop/pulsemeeter.nix:8` (consumer), `modules/features/automatic-updates.nix:15` (`flake = "github:Aljam/nixlab"`).
- Current behavior: #892 added the input and not the lock entries. `nix flake metadata --no-update-lock-file` fails with "requires lock file changes", so the FlakeHub publish workflow has failed on every push to `main` since f3facf2. Any evaluation without that flag resolves the input to upstream `main` at that moment.
- Proposed change: add only the missing lock nodes (`nix flake lock`; 55 insertions, 0 deletions). This is an exception to the `AGENTS.md` rule against touching lock files and needs explicit approval.
- Risk and rollback: low; revert the commit. The pin equals the current upstream `HEAD` (`ae23c79`).
- Validation: `nix flake metadata --no-update-lock-file`; `nix flake check --no-build --no-update-lock-file`; compare `nix eval --raw .#nixosConfigurations.<host>.config.system.build.toplevel.drvPath` for `navi`, `oryx`, `r730xd`.
- Note: the manual lock refresh in #916 was branched before #892 and does not contain these nodes; merged alone it leaves the problem in place. The two pull requests merge cleanly in either order.

### R-S2: `extraInputRules` are inert on the desktops (MEDIUM)

- Files: `hosts/navi/configuration.nix:27-30` and `hosts/oryx/configuration.nix:23-26` (hardcoded `ip saddr 192.168.1.2 tcp dport 9100 accept`); `modules/features/reverse-proxy-backends.nix:14-16, 18-20, 23-27` (the same rule, plus smartctl and HAProxy rules); `modules/roles/server-core.nix:51-52` (only servers enable nftables); `modules/features/prometheus-server.nix:12-18, 215-226` (scrapes `navi` and `oryx` on port 9100); `tests/nftables-input-rules.nix:75-80` and `flake.nix:456-459` (the test covers every host).
- Current behavior: evaluation shows `networking.nftables.enable = false` and `networking.firewall.backend = "iptables"` on `navi` and `oryx`. The NixOS option states that `networking.firewall.extraInputRules` "only works with the nftables based firewall", so on those hosts every rule above is ignored. The desktops allow TCP 22, 27015, 27036, 27037, 27040 and 1714-1764 and nothing on 9100, so by static analysis Prometheus cannot reach their node exporters. Changing the two host blocks leaves the evaluated system derivation unchanged, which confirms they have no effect. `tests/nftables-input-rules.nix` check 5 passes for the desktops because it only inspects rule text, so it gives false assurance.
- Proposed change (human decision, not made): either (a) stop scraping the desktops and remove the dead rules, (b) add an iptables-compatible rule through `networking.firewall.extraCommands` for the monitoring server only, which opens a port and needs approval, or (c) move the desktops to nftables, which is a larger change touching libvirt, VirtualBox, Tailscale and NetworkManager. Then make the test fail when a host sets `extraInputRules` without nftables.
- Risk and rollback: option (b) widens exposure by one source-scoped port; revert the commit. Option (c) is high risk.
- Validation: `nix eval --json .#nixosConfigurations.navi.config.networking.firewall.backend`; from the monitoring host, check the `node` job targets for `navi` and `oryx` on the Prometheus targets page, or `curl -m 3 http://<fleet ip>:9100/metrics`.
- Why no pull request: removing the host blocks alone is a no-op and would erase the only record of intent for something that needs a decision; fixing it widens exposure.

### R-S3: `host-baseline` is not deployed and its script is broken (MEDIUM, latent)

- Files: `modules/features/host-baseline.nix:34-35` and `:46-47`; `docs/HOSTS.md:42` ("Active observability control; keep unchanged"); `modules/features/prometheus-server.nix:179` loads `modules/features/prometheus/rules/host-baseline-rules.yml`; `tests/host-baseline.nix` is not registered in `flake.nix`.
- Current behavior: no host imports the module, so none of the metrics exist and the alerts built on them (SSH hardening, recent audit records, failed units, journal usage) can never fire. The script itself has three defects:
  1. Lines 46-47 use `\\` plus a newline inside a `''` string, which bash rejects (`bash -n` reports a syntax error).
  2. Line 35 parses `journalctl --disk-usage | awk '{print $1}'`; that command prints "Archived and active journals take up 0B in the file system.", so the value is the word "Archived" and the numeric test on line 56 fails.
  3. Line 34 runs `systemctl --user --failed` as the `node-exporter` service user, which has no user bus; with `set -euo pipefail` this exits the script.
- Proposed change (human decision): either fix all three and import the module on the intended hosts, or remove the module, rule file, test, and the docs line. Fixing only the continuation lines would leave the script failing, so it was not proposed on its own.
- Risk and rollback: enabling adds a timer and a textfile writer on each host, a deployment change.
- Validation: build `nixosConfigurations.<host>.config.systemd.services.nixlab-host-baseline.serviceConfig.ExecStart`, run `bash -n` and `shellcheck` on it, and run `tests/host-baseline.nix` in a VM.

### R-S4: weekly lock update cannot open its pull request (LOW)

- File: `.github/workflows/updates.yml`.
- Current behavior: the five most recent scheduled runs (2026-11-02, 11-09, 11-16, 11-23, 11-30) all failed. The log of the 2026-11-30 run ends with "GitHub Actions is not permitted to create or approve pull requests"; the cause of the earlier runs was not inspected. The fleet therefore only gets lock refreshes manually (#916), which affects how fast security updates arrive.
- Proposed change (human decision): enable the repository setting that lets workflows create pull requests, or give the workflow a token that can.
- Risk and rollback: a settings change; reversible in the repository settings.
- Validation: `gh run list --workflow=updates.yml` after the next scheduled run.

### R-S5: invalid line continuations in modules that are not in use (LOW, latent)

- Files: `modules/features/restic-replication.nix:107, 141, 155-165, 195, 215-217`; `flake.nix:401, 406` (`deploy-status`).
- Current behavior: `\\` followed by a newline inside `''` strings is a literal backslash and a command break, not a continuation. The restic replication module is not enabled on any host; `deploy-status` is covered by R-K2. Related: F9 in the security review covers the `*min` defaults of the same module.
- Proposed change: fix together with the decision to enable the module; add a `bash -n` check on the rendered script.
- Risk and rollback: none while the module is disabled.
- Validation: `bash -n` on the rendered `ExecStart` script.

### R-S6: Inkling service hardening (LOW)

- File: `modules/features/inkling-inference.nix:182-215`. The unit sets `NoNewPrivileges` and `PrivateTmp` and leaves `PrivateDevices = false` for the GPUs; it listens on a LAN address with an API key.
- Proposed change: add `ProtectSystem`, `ProtectHome`, `ProtectKernelTunables` and similar, then test with the real GPU. Not attempted because CUDA behavior cannot be validated here.
- Rollback: revert the commit and `systemctl restart` the unit.

### R-S7: unpinned third-party tooling (INFO)

- `users/aljam/modules/core/qwen.nix:28` pulls `ghcr.io/github/github-mcp-server` without a tag or digest; `users/aljam/modules/core/opencode.nix:131` starts an MCP server with `npx`. Both are in disabled configuration (#775 disabled Qwen). Pin by digest or version when they are re-enabled.
- Also `users/aljam/modules/core/ssh-agent.nix:14` sets `addKeysToAgent` with no key lifetime. Low impact; left as is.

### R-D1: duplicated deploy guard (LOW), pull request #918

- Files (before): `flake.nix:256-297`, `299-343`, `345-421`; each repeated the same 31-line guard.
- Change: one `deployPreflight` string used by all three. Rendered scripts are byte-identical (same store paths).
- Rollback: revert the commit.

### R-D2: repeated secret block in `opencode-secret.nix` (LOW), pull request #919

- File (before): `modules/features/opencode-secret.nix:16-44`; three copies of one block, bypassing `mkSecret`.
- Change: `lib.genAttrs` plus `mkSecret`. `config.sops.secrets` and the toplevel derivation are unchanged on `navi`, `oryx` and `r730xd`.
- Rollback: revert the commit.

### R-K1: unreferenced files (INFO)

No file in the repository imports these, and no CI or flake check runs the tests. They are kept because deleting working configuration needs owner intent.

- Modules: `modules/features/desktop-sync-monitoring.nix`, `modules/features/nix-hygiene.nix`, `modules/features/pgadmin.nix`, `modules/features/grafana/haproxy.nix`, `users/aljam/modules/desktop/fish.nix`, `users/aljam/modules/desktop/hyprland-rice.nix`.
- Tests not referenced by `flake.nix`, CI, or docs: `tests/audit-runtime-validation.nix`, `haproxy-observability.nix`, `loki-firewall.nix` (#915 proposes a separate `tests/loki-firewall-rule.nix`), `postgres-dump-verification.nix`, `postgres-dump-verification-script.nix`, `reboot-required.nix`, `host-baseline.nix`.
- Roles `modules/roles/ai-node.nix` and `mail-node.nix` are documented as intentionally retained and were not touched.
- Proposed change: for each, either register the test or remove the file in its own pull request.

### R-K2: `deploy-status` is dead and broken (LOW)

- File: `flake.nix:345-421`. Reads unset variables (`output`, `first`, `up_to_date`), has a stray `fi`, compares numbers with `>` inside `[[ ]]`, and uses `\\`; the SSH forced command on the hosts does not support `nixos-version`. It cannot run today. This is F6 of the security review; remove or reimplement it in one pull request after #918 merges.

### R-D3: repeated host blocks in `ssh-agent.nix` (LOW)

- File: `users/aljam/modules/core/ssh-agent.nix:17-63`; six blocks with the same options. Meets the three-copy rule. Validate by comparing the rendered `programs.ssh.matchBlocks` before and after. Not created: it carries the least value of the candidates, and the review stopped at four pull requests.

### R-D4: restore-drill tests (INFO)

- `tests/*-restore-drill.nix` (19 files) share scaffolding, but ports, API calls, ownership and directory layouts differ in ways that matter, and the VM tests cannot run without KVM. A shared builder would be more complex than the duplication. Not changed.

### R-D5: repeated restic values (INFO)

- `hosts/r730xd/configuration.nix:129-150` repeats `repository` and `randomizedDelay` four times; the same repository path appears in `modules/features/postgres.nix:198` and `modules/roles/desktop-node.nix:60`. They are host-specific values that may diverge; a new option would add a layer. Not changed.

## Pull requests from this review

| PR | Branch | Concern | Labels |
| --- | --- | --- | --- |
| #917 | `security/pin-pulsemeeter-lock` | R-S1 | security, draft, needs-review |
| #918 | `refactor/deploy-preflight` | R-D1 | refactor, draft, needs-review |
| #919 | `refactor/opencode-secret-mksecret` | R-D2 | refactor, draft, needs-review |
| this one | `docs/kiss-dry-review-2026-12-04` | review document | draft, needs-review |

## Assumptions to confirm

1. Updating `flake.lock` for R-S1 is acceptable despite the `AGENTS.md` rule.
2. The desktops are meant to be scraped by Prometheus (the storage alerts exclude `navi` and `oryx` file systems, which suggests so), so R-S2 is a real gap and not a deliberate omission.
3. `host-baseline` is meant to be active, as `docs/HOSTS.md` says.
4. The unreferenced files in R-K1 are intentional and stay until the owner decides.
5. The `pulsemeeter` upstream repository is trusted at the pinned revision.
