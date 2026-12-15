# Pending changes

This page tracks pull requests that were open or merged after the documentation baseline. The rest of the documentation describes `main` at commit `abb49ec`, found by static reading (no Nix evaluation was run). Facts were first read at `ef21bcc`. The only non-documentation changes merged since then are #927, #928, #939, #940 (host-baseline), #932 (`updates.yml`) and #930 (radio crossfade), and the documents were re-checked against them. Where behaviour depends on an open pull request, the page that describes it carries a note in the form `Pending PR #NNN`.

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

None. [#922](https://github.com/aljam/nixlab/pull/922), [#925](https://github.com/aljam/nixlab/pull/925) and [#935](https://github.com/aljam/nixlab/pull/935) have merged and are listed under [Merged since the baseline](#merged-since-the-baseline). There are no open pull requests on GitHub (checked 2026-12-14).

What the three pull requests changed:

| PR | Base | What it changes | Hosts affected | Needs before or after merge |
|---|---|---|---|---|
| [#922](https://github.com/aljam/nixlab/pull/922) | `main` | Removes the `qwen-local` OpenCode provider (added back by merged [#1136](https://github.com/aljam/nixlab/pull/1136)), the `QWEN_API_KEY` loading block and `users/aljam/modules/core/qwen.nix` (with its import in `users/aljam/home-gui.nix`) | navi, oryx | Full build of both desktops; check that `opencode` still starts. [Stale encrypted secrets](#stale-encrypted-secrets) |
| [#925](https://github.com/aljam/nixlab/pull/925) | `main` | Puts `inkling-inference` on the shared systemd baseline (`roles.security.systemdHardenedServices`), keeps `PrivateDevices = false`, adds `ProcSubset = "all"`, an empty `CapabilityBoundingSet`, `RestrictNamespaces`, `RestrictAddressFamilies` and `SystemCallArchitectures = native` | r730 | GPU path was not exercised in the pull request. After deploy: `systemctl status inkling-inference`, `journalctl -u inkling-inference -b`, `nvidia-smi`, a request from an allowed client |
| [#935](https://github.com/aljam/nixlab/pull/935) | `main` | Deletes `modules/features/pgadmin.nix` and removes pgAdmin rows and the recovery section from `docs/runbooks/service-recovery-matrix.md`, `docs/audits/sops-secret-consumers.md` and `docs/audits/service-enable-flags.md`. Per its description the toplevel derivations of all five hosts are unchanged | None at build level | [Stale encrypted secrets](#stale-encrypted-secrets) |

## Merge order and dependencies

The three pull requests were independent of each other. The host-baseline stack (#927, #928, #939, #940) has merged, so there is no longer a stacked branch.

## Owner actions

These are things no pull request does and no documentation can do.

| Pull request | Action | Where |
|---|---|---|
| merged #932 | Turn on repository setting Allow auto-merge | GitHub repository settings, General |
| merged #932 | Create a GitHub App and add repository variable `FLAKE_BOT_CLIENT_ID` and secret `FLAKE_BOT_PRIVATE_KEY`, or add secret `FLAKE_UPDATE_PAT` | GitHub repository settings. Steps are in [`FLAKE-UPDATE-AUTOMATION.md`](FLAKE-UPDATE-AUTOMATION.md) |
| merged #932 | Run `gh workflow run updates.yml -f auto_merge=false` once and inspect the result | Local shell |
| merged #928 | Confirm the collector on each server after it activates this revision: `systemctl status nixlab-host-baseline.timer nixlab-host-baseline.service` and the `.prom` file under `/var/lib/node-exporter/textfile`. Check that the four host-baseline alerts are not firing | r820, r730, r730xd |
| #925 | Verify GPU inference after deploy | r730 |
| #922, #935, merged #921 and #933 | Remove stale entries from encrypted files | See next section |
| #922 | Remove the orphaned `~/.qwen/` directory on navi and oryx if present | Desktops |
| #935 | If a pgAdmin service or `/var/lib/pgadmin` ever existed on r820, remove the leftover state by hand | r820 |

## Stale encrypted secrets

Several merged pull requests remove code that used a secret, but none of them edits the encrypted files, because secrets are out of scope for those reviews. The entries below may still exist inside `secrets/*.yaml`.

| Entry | Source | Why it matters | Verified |
|---|---|---|---|
| Qwen API key entry in `secrets/common.yaml` | Descriptions of #921 and #922 say it exists and that no `sops.secrets` declaration referenced it | `common.yaml` is decryptable by every host, so the value is available to every host that holds an age key | No. Not read here |
| `smtp_relay_password`, `mail_password_aljam` | Description of #933. The allowlist entries in `modules/roles/common.nix` are already gone | Unused credentials that stay decryptable | No |
| `pgadmin_password` in `secrets/database.yaml` | Description of #935 | Same | No |

Documentation can not confirm any of this, because reading the encrypted files is forbidden by `AGENTS.md`. To resolve it, the owner opens each file with `sops`, removes the keys, and commits the re-encrypted file. Follow [Secrets](SECRETS.md#rotate-a-secret) for the editing workflow. Because the old values were decryptable by all recipients of those files, treat removal as a cleanup and consider rotating any credential that was ever valid outside the lab (the Qwen API key and the mail relay credential) following [Rotate a secret](SECRETS.md#rotate-a-secret). After #935 merges, update the pgAdmin comment at `.sops.yaml` line 30 and the references in `docs/runbooks/sops-secret-compromise.md`, as its description asks.

## Documents to update after merging

| After merging | Documents and what to change |
|---|---|
| #922 | Done: [`hosts/navi.md`](hosts/navi.md) OpenCode row and note, [`hosts/oryx.md`](hosts/oryx.md) note |
| #925 | Done: [Modules](MODULES.md) hardening section, [`hosts/r730.md`](hosts/r730.md) |
| #935 | Done: [Modules](MODULES.md) orphan row, [Known gaps](KNOWN-GAPS.md) KG-29 |

Search for leftovers with:

```bash
rg -n "Pending PR|Pending PRs|pending PR|Pending \[#" README.md CACHIX.md tests/README.md docs
```

## Merged since the baseline

These pull requests merged after the documentation work started and are already reflected in the pages.

| PR | Effect on `main` |
|---|---|
| [#1237](https://github.com/aljam/nixlab/pull/1237) | Removes unused Grafana dashboard files and the `disk-utilities` module, shares the public-endpoint check helper, and builds Qwen4 and Inkling from one `llama-inference.nix` module. Option names and the generated start scripts are unchanged |
| [#922](https://github.com/aljam/nixlab/pull/922) | Removes the `qwen-local` OpenCode provider (added back by merged [#1136](https://github.com/aljam/nixlab/pull/1136)), the `QWEN_API_KEY` loading block and `users/aljam/modules/core/qwen.nix` |
| [#925](https://github.com/aljam/nixlab/pull/925) | Puts `inkling-inference` on the shared systemd baseline (`roles.security.systemdHardenedServices`) |
| [#935](https://github.com/aljam/nixlab/pull/935) | Deletes `modules/features/pgadmin.nix` |
| [#920](https://github.com/aljam/nixlab/pull/920) | Adds `docs/code-reviews/2026-12-04-kiss-dry-review.md`, a review written at an older commit. Finding R-S2 (inert desktop firewall rules) is resolved by #931, and its pull requests #918 and #919 merged, while #917 was closed |
| [#927](https://github.com/aljam/nixlab/pull/927) | Repairs the `host-baseline` collector: line continuations, journal size computed from files, audit directory `/var/log/audit`, runs as root with the existing sandbox, case-insensitive `sshd -T` match. Removes the `failed_user_units` metric and `FailedUserUnits` alert |
| [#928](https://github.com/aljam/nixlab/pull/928) | Imports `host-baseline.nix` in `modules/roles/server-core.nix` and enables it, so r730, r730xd and r820 run the collector every 15 minutes. Desktops do not import `server-core` and do not run it |
| [#939](https://github.com/aljam/nixlab/pull/939) | Raises the `journalUsageLimitBytes` default to 2 GiB to match journald `SystemMaxUse`, and `JournalUsageHigh` compares `nixlab_host_baseline_journal_usage_exceeded == 1` |
| [#940](https://github.com/aljam/nixlab/pull/940) | Registers `checks.<system>.host-baseline` and repairs `tests/host-baseline.nix`. The check count is 50 |
| [#942](https://github.com/aljam/nixlab/pull/942) | Updates one paragraph of `docs/code-reviews/2026-12-04-kiss-dry-review.md` to record the merged host-baseline stack |
| [#930](https://github.com/aljam/nixlab/pull/930) | New option `modules.features.radio.crossfadeDuration` (default `3.0` seconds, `0.0` disables). `modules/features/radio.nix` wraps the default stream and every station playlist in `crossfade()` through one `fade` helper. Only r730xd enables `radio`. No check runs the generated Liquidsoap script, so the first evidence is the log after r730xd activates this revision |
| [#932](https://github.com/aljam/nixlab/pull/932) | `updates.yml` opens the `flake.lock` pull request with a GitHub App or PAT token and enables squash auto-merge. Adds `docs/FLAKE-UPDATE-AUTOMATION.md` and a review under `docs/code-reviews/`. Needs the owner actions below before the first run |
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
| [#915](https://github.com/aljam/nixlab/pull/915) | Adds the `loki-firewall-rule` check, raising the check count from 48 to 49 (50 with #940) |

Pull requests #911 to #914 and #916 were already in the baseline.

## Closed without merging

| PR | Note |
|---|---|
| [#910](https://github.com/aljam/nixlab/pull/910), [#917](https://github.com/aljam/nixlab/pull/917), [#924](https://github.com/aljam/nixlab/pull/924) | Closed, not merged. Nothing in the documentation depends on them. The review in #920 still mentions #917 |

## Merge conflicts with this documentation set

The documentation set merged in [#941](https://github.com/aljam/nixlab/pull/941). #932 was brought up to date with it before merging. #922, #925 and #935 have since merged.
