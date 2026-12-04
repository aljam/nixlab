# Pending changes

This page tracks pull requests that were open or merged after the documentation baseline. The rest of the documentation describes `main` at commit `ef21bcc`, found by static reading (no Nix evaluation was run). Where behaviour depends on an open pull request, the page that describes it carries a note in the form `Pending PR #NNN`.

Update this page when a pull request merges: move its row to [Merged since the baseline](#merged-since-the-baseline), then fix the notes listed under "Documents to update".

## Contents

- [Open pull requests](#open-pull-requests)
- [Merge order and dependencies](#merge-order-and-dependencies)
- [Owner actions](#owner-actions)
- [Stale encrypted secrets](#stale-encrypted-secrets)
- [Documents to update after merging](#documents-to-update-after-merging)
- [Merged since the baseline](#merged-since-the-baseline)
- [Closed without merging](#closed-without-merging)
- [Merge conflicts with this documentation set](#merge-conflicts-with-this-documentation-set)

## Open pull requests

All nine are drafts by `aljam`. Details are taken from the pull request descriptions and file lists, not from running them.

| PR | Base | What it changes | Hosts affected | Needs before or after merge |
|---|---|---|---|---|
| [#922](https://github.com/aljam/nixlab/pull/922) | `main` | Removes the `qwen-local` OpenCode provider, the `QWEN_API_KEY` loading block and `users/aljam/modules/core/qwen.nix` (with its import in `users/aljam/home-gui.nix`) | navi, oryx | Full build of both desktops; check that `opencode` still starts. [Stale encrypted secrets](#stale-encrypted-secrets) |
| [#925](https://github.com/aljam/nixlab/pull/925) | `main` | Puts `inkling-inference` on the shared systemd baseline (`roles.security.systemdHardenedServices`), keeps `PrivateDevices = false`, adds `ProcSubset = "all"`, an empty `CapabilityBoundingSet`, `RestrictNamespaces`, `RestrictAddressFamilies` and `SystemCallArchitectures = native` | r730 | GPU path was not exercised in the pull request. After deploy: `systemctl status inkling-inference`, `journalctl -u inkling-inference -b`, `nvidia-smi`, a request from an allowed client |
| [#927](https://github.com/aljam/nixlab/pull/927) | `main` | Repairs the `host-baseline` collector (line continuations, journal size computation, audit directory, runs as root, case-insensitive `sshd -T` match) and removes the `failed_user_units` metric and `FailedUserUnits` alert. Module stays imported by no host | `r730xd` toplevel changes through the Prometheus rule file | Merge first in the host-baseline stack |
| [#928](https://github.com/aljam/nixlab/pull/928) | `security/host-baseline-fix` (#927) | Imports `host-baseline.nix` in `modules/roles/server-core.nix` and sets `modules.features.host-baseline.enable = true` | r730, r730xd, r820 | Deploy one host first. Metrics and alerts become live on all three servers. See [Monitoring](MONITORING.md) |
| [#930](https://github.com/aljam/nixlab/pull/930) | `main` | New option `modules.features.radio.crossfadeDuration` (default `3.0` seconds, `0.0` disables) wrapping every Liquidsoap playlist in `crossfade()` | r730xd | Rebuild r730xd, check `journalctl -u liquidsoap-radio`, listen across a track change |
| [#932](https://github.com/aljam/nixlab/pull/932) | `main` | Rewrites `.github/workflows/updates.yml` to open `flake.lock` pull requests with a GitHub App or PAT token and enable auto-merge. Adds `docs/FLAKE-UPDATE-AUTOMATION.md` (already copied into this documentation set with a pending banner) and a review under `docs/code-reviews/`; edits `docs/UPDATES.md` and `docs/README.md` | None | [Owner actions](#owner-actions) first, or the workflow fails with its guard message |
| [#935](https://github.com/aljam/nixlab/pull/935) | `main` | Deletes `modules/features/pgadmin.nix` and removes pgAdmin rows and the recovery section from `docs/runbooks/service-recovery-matrix.md`, `docs/audits/sops-secret-consumers.md` and `docs/audits/service-enable-flags.md`. Per its description the toplevel derivations of all five hosts are unchanged | None at build level | [Stale encrypted secrets](#stale-encrypted-secrets) |
| [#939](https://github.com/aljam/nixlab/pull/939) | `security/host-baseline-fix` (#927) | Raises the `journalUsageLimitBytes` default from 1 GiB to 2 GiB to match `SystemMaxUse = "2G"`, and makes `JournalUsageHigh` use `nixlab_host_baseline_journal_usage_exceeded == 1` | r730xd (rule file) | Only meaningful once #928 enables the collector |
| [#940](https://github.com/aljam/nixlab/pull/940) | `security/host-baseline-fix` (#927) | Registers `checks.<system>.host-baseline` in `flake.nix` and repairs `tests/host-baseline.nix` | None | The check builds a VM, so `security.yml` needs KVM on the runner to finish within its time limit. Check count rises from 49 to 50 |

## Merge order and dependencies

```mermaid
flowchart LR
  main[main ef21bcc]
  p927[#927 repair collector]
  p928[#928 enable on servers]
  p939[#939 journal threshold]
  p940[#940 register VM test]
  main --> p927
  p927 --> p928
  p927 --> p939
  p927 --> p940
```

- #928, #939 and #940 are based on the branch of #927. Merge #927 first. GitHub then retargets the others to `main`.
- #922, #925, #930, #932 and #935 are independent of each other and of the host-baseline stack.
- #927, #928, #939 and #940 all touch the host-baseline module, its rule file or its audit page. If any of them is rebased independently, expect conflicts in `modules/features/host-baseline.nix`, `modules/features/prometheus/rules/host-baseline-rules.yml` and `docs/audits/host-baseline.md`.
- Recommendation (not a repository fact): merge #928 after #927 and #940. Enabling the collector on three servers before the VM test exists removes the only automated evidence that it works.

## Owner actions

These are things no pull request does and no documentation can do.

| Pull request | Action | Where |
|---|---|---|
| #932 | Turn on repository setting Allow auto-merge | GitHub repository settings, General |
| #932 | Create a GitHub App and add repository variable `FLAKE_BOT_CLIENT_ID` and secret `FLAKE_BOT_PRIVATE_KEY`, or add secret `FLAKE_UPDATE_PAT` | GitHub repository settings. Steps are in `docs/FLAKE-UPDATE-AUTOMATION.md` once merged |
| #932 | Run `gh workflow run updates.yml -f auto_merge=false` once and inspect the result | Local shell |
| #928 | Deploy to one server first and run `systemctl start nixlab-host-baseline.service`, then check its status | Target host |
| #925 | Verify GPU inference after deploy | r730 |
| #922, #935, merged #921 and #933 | Remove stale entries from encrypted files | See next section |
| #922 | Remove the orphaned `~/.qwen/` directory on navi and oryx if present | Desktops |
| #935 | If a pgAdmin service or `/var/lib/pgadmin` ever existed on r820, remove the leftover state by hand | r820 |

## Stale encrypted secrets

Several merged and open pull requests remove code that used a secret, but none of them edits the encrypted files, because secrets are out of scope for those reviews. The entries below may still exist inside `secrets/*.yaml`.

| Entry | Source | Why it matters | Verified |
|---|---|---|---|
| Qwen API key entry in `secrets/common.yaml` | Descriptions of #921 and #922 say it exists and that no `sops.secrets` declaration referenced it | `common.yaml` is decryptable by every host, so the value is available to every host that holds an age key | No. Not read here |
| `smtp_relay_password`, `mail_password_aljam` | Description of #933. The allowlist entries in `modules/roles/common.nix` are already gone | Unused credentials that stay decryptable | No |
| `pgadmin_password` in `secrets/database.yaml` | Description of #935 | Same | No |

Documentation can not confirm any of this, because reading the encrypted files is forbidden by `AGENTS.md`. To resolve it, the owner opens each file with `sops`, removes the keys, and commits the re-encrypted file. Follow [Secrets](SECRETS.md#rotate-a-secret) for the editing workflow. Because the old values were decryptable by all recipients of those files, treat removal as a cleanup and consider rotating any credential that was ever valid outside the lab (the Qwen API key and the mail relay credential) following [Rotate a secret](SECRETS.md#rotate-a-secret). After #935 merges, update the pgAdmin comment at `.sops.yaml` line 30 and the references in `docs/runbooks/sops-secret-compromise.md`, as its description asks.

## Documents to update after merging

| After merging | Documents and what to change |
|---|---|
| #922 | [`hosts/navi.md`](hosts/navi.md) OpenCode row and pending note, [`hosts/oryx.md`](hosts/oryx.md) pending note, [Secrets](SECRETS.md) observation |
| #925 | [Modules](MODULES.md) hardening section, [Testing and CI](TESTING-AND-CI.md) coverage note, [`hosts/r730.md`](hosts/r730.md) |
| #927 | [Modules](MODULES.md) `host-baseline` row, [Hosts](HOSTS.md), [Known gaps](KNOWN-GAPS.md) KG-29 and KG-20 |
| #928 | [Hosts](HOSTS.md), every host page under [`hosts/`](hosts/), [Monitoring](MONITORING.md), [Known gaps](KNOWN-GAPS.md) KG-29 |
| #930 | [`hosts/r730xd.md`](hosts/r730xd.md) radio section |
| #932 | [Updates](UPDATES.md), [Architecture](ARCHITECTURE.md), [Security](SECURITY.md), [Known gaps](KNOWN-GAPS.md) |
| #935 | [Modules](MODULES.md) orphan row, [Secrets](SECRETS.md) pgAdmin row, [Known gaps](KNOWN-GAPS.md) KG-29 |
| #939 | [Known gaps](KNOWN-GAPS.md) |
| #940 | [Testing and CI](TESTING-AND-CI.md) (check count and unregistered list), [`../tests/README.md`](../tests/README.md), [Modules](MODULES.md), [Known gaps](KNOWN-GAPS.md) |

Search for leftovers with:

```bash
rg -n "Pending PR|Pending PRs|pending PR|Pending \[#" README.md CACHIX.md tests/README.md docs
```

## Merged since the baseline

These fourteen pull requests merged after the documentation work started and are already reflected in the pages.

| PR | Effect on `main` |
|---|---|
| [#920](https://github.com/aljam/nixlab/pull/920) | Adds `docs/code-reviews/2026-12-04-kiss-dry-review.md`, a review written at an older commit. Finding R-S2 (inert desktop firewall rules) is resolved by #931, and its pull requests #918 and #919 merged, while #917 was closed |
| [#918](https://github.com/aljam/nixlab/pull/918) | `flake.nix` shares one `deployPreflight` guard between the `deploy` and `deploy-plan` apps |
| [#919](https://github.com/aljam/nixlab/pull/919) | `modules/features/opencode-secret.nix` declares its three secrets through `mkSecret` (same owner and mode) |
| [#921](https://github.com/aljam/nixlab/pull/921) | Removes the disabled `qwen-inference` module and its import in `hosts/r730/configuration.nix` |
| [#923](https://github.com/aljam/nixlab/pull/923) | `users/aljam/modules/core/ssh-agent.nix` builds host entries with a `mkHost` helper |
| [#926](https://github.com/aljam/nixlab/pull/926) | Removes the broken `deploy-status` app. Apps are now `deploy` and `deploy-plan` |
| [#929](https://github.com/aljam/nixlab/pull/929) | Repairs `restic-replication` scripts and timer delays (defaults `15m` and `30m`). The module is still imported by no host |
| [#931](https://github.com/aljam/nixlab/pull/931) | Removes inert `extraInputRules` from the desktop host files and the `reverse-proxy-backends` import from `desktop-node.nix`. `nftables-input-rules` now fails a non-nftables host that sets `extraInputRules` |
| [#933](https://github.com/aljam/nixlab/pull/933) | Removes `mail-node` and `ai-node` roles, `docs/MAIL.md` and the mail entries in `sopsAllowedRootSecrets` |
| [#934](https://github.com/aljam/nixlab/pull/934) | Removes the unused `nix-builder` module |
| [#936](https://github.com/aljam/nixlab/pull/936) | Removes `desktop-sync-monitoring`, `nix-hygiene`, `pawtunes` and `reboot-required` with its test |
| [#937](https://github.com/aljam/nixlab/pull/937) | Removes the unprovisioned HAProxy dashboard module, `assets/haproxy.json` and `tests/haproxy-observability.nix`. The Prometheus scrape job and alerts stay |
| [#938](https://github.com/aljam/nixlab/pull/938) | Removes the unregistered `loki-firewall` and `postgres-dump-verification` tests |
| [#915](https://github.com/aljam/nixlab/pull/915) | Adds the `loki-firewall-rule` check, raising the check count from 48 to 49 |

Pull requests #911 to #914 and #916 were already in the baseline.

## Closed without merging

| PR | Note |
|---|---|
| [#910](https://github.com/aljam/nixlab/pull/910), [#917](https://github.com/aljam/nixlab/pull/917), [#924](https://github.com/aljam/nixlab/pull/924) | Closed, not merged. Nothing in the documentation depends on them. The review in #920 still mentions #917 |

## Merge conflicts with this documentation set

Trial merges of every open pull request into this branch (made before merging this branch) found one conflicting pull request:

| Pull request | Files in common | Resolution |
|---|---|---|
| #932 | `docs/README.md`, `docs/UPDATES.md`, `docs/FLAKE-UPDATE-AUTOMATION.md` (added by both) | This documentation set adds a copy of `docs/FLAKE-UPDATE-AUTOMATION.md` with a pending banner, and keeps its own `docs/README.md` and `docs/UPDATES.md`. When #932 is brought up to date with `main`, keep `main`'s `docs/README.md` and `docs/UPDATES.md`, drop the stale `MAIL.md` line that #932 still carries, and take #932's version of `docs/FLAKE-UPDATE-AUTOMATION.md` without the banner |
| #927, #928, #935 | `docs/audits/*`, `docs/runbooks/*` | This documentation set does not rewrite those files. No conflict |

After #932 merges, delete the pending banners in `docs/FLAKE-UPDATE-AUTOMATION.md`, `docs/UPDATES.md` and the `Pending PR` notes in [Architecture](ARCHITECTURE.md#change-lifecycle) and [Known gaps](KNOWN-GAPS.md).
