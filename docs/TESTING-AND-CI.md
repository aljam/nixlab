# Testing and CI

Every check, test and workflow that exists in the repository, how to run them, what each CI gate validates, and what nothing validates. The command to run before opening a pull request is in [Contributing](CONTRIBUTING.md#required-validation).

State described: `main` at `abb49ec`, from static reading. Nix is not run in the documentation environment, so pass or fail results are not claimed. Pending changes are in [Pending changes](PENDING-CHANGES.md).

## Contents

- [Layers](#layers)
- [Run tests locally](#run-tests-locally)
- [Flake checks](#flake-checks)
- [Packages run only by the nightly workflow](#packages-run-only-by-the-nightly-workflow)
- [Test files that are not registered](#test-files-that-are-not-registered)
- [GitHub workflows](#github-workflows)
- [Dependency automation](#dependency-automation)
- [What CI validates](#what-ci-validates)
- [Coverage limits](#coverage-limits)
- [Add a test](#add-a-test)

## Layers

| Layer | Where | Runs | What it proves |
|---|---|---|---|
| Format | `nix fmt` (`nixfmt-tree`) | `ci.yml` job `format` | Nix files are formatted |
| Evaluation | `nix flake check --no-build`, host `drvPath` evaluation | `ci.yml` job `nix-check` | The flake and every host configuration evaluate, including all NixOS assertions |
| Checks | `checks.x86_64-linux.*`, 51 derivations | `nix flake check` in `security.yml` and in `deploy`/`deploy-plan` | Policy, exposure, monitoring wiring, restore drills, VM behaviour |
| Host builds | `nixosConfigurations.<host>.config.system.build.toplevel` | `ci.yml` job `build-hosts` on push to `main` and manual runs | All five hosts build and their closures reach the cache |
| Nightly VM tests | Three attributes | `vm-tests.yml` | Firewall isolation, admin isolation, monitoring health |
| Repository security | Python scripts, Gitleaks, Trivy, OSV | `security.yml` and others | SOPS policy, pinned actions, secrets in history, image and dependency vulnerabilities |
| Live edge | `scripts/check-public-endpoints.sh` | `edge-security.yml` daily | Public endpoints answer with HSTS and TLS 1.2 or newer |

## Run tests locally

Prerequisites: Nix with flakes ([Getting started](GETTING-STARTED.md)). VM tests need KVM for reasonable speed. Without `/dev/kvm` NixOS tests fall back to software emulation and can take much longer.

```bash
# Formatting (rewrites files in place; commit the result)
nix fmt

# Fast evaluation only: no checks are built
nix flake check --no-build --print-build-logs

# Everything, exactly like the security workflow. Builds all 48 checks including VM tests
nix flake check --show-trace

# One check, with the build log
nix build -L .#checks.x86_64-linux.service-exposure

# One VM test
nix build -L .#checks.x86_64-linux.alert-delivery

# The two packages that only the nightly workflow runs
nix build -L .#firewall-isolation
nix build -L .#admin-isolation

# Evaluate one host, no build
nix eval --raw .#nixosConfigurations.r820.config.system.build.toplevel.drvPath

# Build one host
nix build -L .#nixosConfigurations.r820.config.system.build.toplevel
```

Notes:

- `nix build` of a `runNixOSTest` derivation runs the test. There is nothing to start afterwards. The earlier `./result/bin/nixos-test-driver` instruction in `tests/README.md` does not describe these derivations. For an interactive session, the standard nixpkgs attribute is `.driverInteractive`, which this repository does not use.
- Restore drills use synthetic data and local services only. They never touch production data or secrets.
- The SOPS checks do not decrypt anything. `sops-recovery` is static. The script form is `bash scripts/sops-recovery-drill.sh --all` ([Secrets](SECRETS.md#recovery-drill)).
- The security audit scripts under `scripts/` need `pyyaml` from `requirements-security.txt`:

```bash
python3 -m pip install --require-hashes -r requirements-security.txt   # use a virtual environment
python3 scripts/check-action-pins.py
python3 scripts/check-ssh-key-comments.py
python3 scripts/check-security-invariants.py     # evaluates r730xd, needs Nix
bash scripts/check-public-endpoints.sh docs/public-endpoints.json   # sends real HTTPS requests to public hostnames
```

The last command contacts the public internet endpoints. The SOPS scripts are listed in [Secrets](SECRETS.md#recipient-audit).

## Flake checks

Defined in `flake.nix` under `checks.x86_64-linux`. VM means a NixOS virtual-machine test (`pkgs.testers.runNixOSTest` or an equivalent). Eval means an evaluation or `runCommand` check with no VM. Purpose text comes from the test sources; it describes intent, not a pass result.

### Policy and exposure

| Check | Kind | What it covers |
|---|---|---|
| `service-exposure` | Eval | Fleet-wide exposure invariants complementing `security-policy.nix` |
| `nftables-input-rules` | Eval | The custom nftables input rules each host generates are well formed and cover the proxy backend ports, node exporter and Loki. Since [#931](https://github.com/aljam/nixlab/pull/931) it also fails a host whose firewall backend is not nftables but which sets `extraInputRules`, because such rules are silently ignored |
| `loki-firewall-rule` | Eval | Added by [#915](https://github.com/aljam/nixlab/pull/915). For each host that runs Loki on a non-loopback address, every TCP/3100 input rule has the shape `ip saddr <sources> tcp dport 3100 accept`, every source is inside the LAN subnet and no wider than a /24, 3100 is not opened through `allowedTCPPorts`, ranges or UDP, and Loki's gRPC port 9096 is not opened. It complements `nftables-input-rules` ([Networking](NETWORKING.md#loki)) |
| `public-service-hardening` | Eval | Security baseline for services published through the HAProxy gateway |
| `public-endpoint-inventory` | Eval | Structure and consistency of `docs/public-endpoints.json` |
| `public-service-recovery-drill` | Eval | The repository keeps the controls needed to recover public services |
| `upgrade-rollback` | Eval | The upgrade rollback script passes shellcheck, every host that enables `upgrade-rollback` has the gate, prepare and check wired into `nixos-upgrade` and watches sshd, and the script behaves against stubbed `systemctl`, `nix-env`, `systemd-run` and `git` (healthy upgrade, rollback, bad-revision skip, manual deploy untouched, concurrent switch, no target, dry run, reboot) using `tests/fixtures/upgrade-rollback` |
| `deploy-behavior` | Eval | Deploy and plan apps refuse unsafe states, `deploy-plan` never connects or invokes `deploy-rebuild`, and the `deploy` app behaves against stubbed `git` and `ssh` using `tests/fixtures/deploy` |
| `sops-recovery` | Eval | Static, non-decrypting check of SOPS creation-rule coverage and recipient authorisation. `tests/sops-recovery-check.py` receives `.sops.yaml` and the `secrets/` directory as inputs, so any change to either invalidates the derivation |
| `postgresql-database-isolation` | VM | Per-database users cannot reach each other's databases |
| `postgresql-auth` | VM | PostgreSQL authentication rules (from `runtime-isolation.nix`) |

### Monitoring and alerting

| Check | Kind | What it covers |
|---|---|---|
| `alert-routing` | Eval | Alertmanager routes severity to the right receiver |
| `alert-delivery` | VM | Alertmanager to ntfy delivery and recovery, using the test-only `nixlab-alert-test` helper |
| `monitoring-coverage` | Eval | Every host and service has scrape and rule coverage |
| `monitoring-health` | VM | Monitoring stack health (from `runtime-isolation.nix`). Also in the nightly matrix |
| `backup-assurance` | Eval | Backup freshness metrics, alerts and dashboard metrics exist |
| `disk-health` | Eval | Hosts that enable `disk-health` export SMART and pool metrics |
| `storage-capacity` | VM | Prometheus capacity alert rules fire on synthetic data |
| `upstream-network` | VM | Prometheus rules for upstream DNS and DHCP behave on synthetic metrics. The production exporters that would feed them do not exist ([KG-20](KNOWN-GAPS.md#kg-20-alerts-that-cannot-fire)) |
| `deployment-freshness` | VM | The drift metrics timer writes freshness data |
| `drift-detection` | VM | The drift collector notices a stopped service |
| `nix-gc-policy`, `nix-gc-observability` | VM | Garbage-collection retention policy and metrics |
| `host-baseline` | VM | The `nixlab-host-baseline` collector runs inside its sandbox, reports a hardened `sshd` as healthy, writes the baseline metrics, and node exporter serves them. It asserts that the audit and failed-unit metrics are present, not their values (the VM has no audit module). Registered by [#940](https://github.com/aljam/nixlab/pull/940) |
| `tailscale-health` | VM | The Tailscale health units exist, and the health service writes `tailscaled_*` metrics |
| `tailscale-observability` | Eval | Required Tailscale alert, metric and dashboard names exist |
| `power-profiles` | Eval | Hosts using the `power-profiles` feature wire it correctly |
| `secure-boot` | Eval | Hosts that enable `secureBoot` have Lanzaboote on, GRUB and `systemd-boot` off, keys outside the Nix store and a configuration limit |
| `restic-replication` | Eval | Replication scripts evaluate. The module is imported by no host (the check imports it itself), so it does not prove any host replicates. [#929](https://github.com/aljam/nixlab/pull/929) repaired the scripts and left the module disabled ([KG-30](KNOWN-GAPS.md#kg-30-coverage-limits)) |

### Service behaviour

| Check | Kind | What it covers |
|---|---|---|
| `servarr-media-access` | VM | Servarr service users can create and read files with the shared `media` group |
| `host-rebuild-recovery-drill` | VM | A rebuilt host keeps recovery-critical configuration |

### Restore drills

All are VM tests. Each creates representative data, backs it up, destroys it and restores it. They validate the recovery procedure, not production backups.

`alertmanager-restore-drill`, `bazarr-restore-drill`, `grafana-restore-drill`, `homepage-restore-drill`, `jellyfin-restore-drill`, `jellyseerr-restore-drill`, `lidarr-restore-drill`, `loki-restore-drill`, `matrix-restore-drill`, `peertube-restore-drill`, `postgresql-restore-drill`, `prometheus-restore-drill`, `prowlarr-restore-drill`, `qbittorrent-restore-drill`, `radio-restore-drill`, `shoko-restore-drill`, `sonarr-radarr-restore-drill`, `vaultwarden-restore-drill`.

Procedures: [Backups](BACKUPS.md), [`runbooks/restic-restore-drill.md`](runbooks/restic-restore-drill.md), [`runbooks/postgresql-restore-drill.md`](runbooks/postgresql-restore-drill.md).

## Packages run only by the nightly workflow

| Attribute | Source | Purpose |
|---|---|---|
| `packages.x86_64-linux.firewall-isolation` | `tests/firewall.nix` | Four machines on one LAN. Proves only the reverse proxy can reach protected ports and PostgreSQL accepts only its allowed client |
| `packages.x86_64-linux.admin-isolation` | `tests/runtime-isolation.nix` | Administrative service isolation |

`nix flake check` evaluates these packages but does not build them. They run only through `vm-tests.yml` (and by hand).

## Test files that are not registered

None. `tests/default.nix` registers every `.nix` file in `tests/` as a check, apart from `firewall.nix` and `runtime-isolation.nix`, which are instantiated elsewhere. The last unregistered file, `audit-runtime-validation.nix`, was deleted because it asserted audit watch rules that `modules/features/audit-logging.nix` never defines.

Five other unregistered files existed at the earlier baseline and were removed by merged pull requests: `loki-firewall.nix` and the two `postgres-dump-verification` files ([#938](https://github.com/aljam/nixlab/pull/938)), `haproxy-observability.nix` ([#937](https://github.com/aljam/nixlab/pull/937)) and `reboot-required.nix` ([#936](https://github.com/aljam/nixlab/pull/936)). Run `git log --diff-filter=D --name-only -- tests` to see them.

See [KG-29](KNOWN-GAPS.md#kg-29-orphan-modules-and-unregistered-tests).

## GitHub workflows

All workflows use `ubuntu-latest`. Third-party actions are pinned to full commit SHAs, which `scripts/check-action-pins.py` enforces.

| Workflow | Trigger | Jobs and gates | Blocks merge? |
|---|---|---|---|
| `ci.yml` | PR, push to `main`, manual | `changes` (path filter); `format` (`nix fmt -- --ci`, `continue-on-error: true`); `nix-check` (`nix flake check --no-build`, then evaluates every host `drvPath`; skipped on PRs that touch no Nix-related path); `select-hosts`; `build-hosts` (push and manual only, matrix over the selected hosts, pushes closures to `aljam`); `summary` | Unknown. Branch protection is not visible. `format` is advisory because of `continue-on-error` ([KG-32](KNOWN-GAPS.md#kg-32-ci-gates-are-partly-advisory)) |
| `security.yml` | PR, push to `main`, weekly (Mon 03:23) | `gitleaks`; `security-invariants` (pinned actions, SSH key comments, explicit SOPS rules, recipients, file consistency, usage, host authorisation, `check-security-invariants.py`); `sops-recovery-drill` (`--all`, keyless); `nix` named "Evaluate Nix checks" (`nix flake check --show-trace`, builds all 48 checks) | Unknown. The job name "Evaluate Nix checks" is the one PR #932 says the `Protect main` ruleset requires. Unverified |
| `vm-tests.yml` | Nightly 04:00 UTC, manual | Matrix: `checks.x86_64-linux.monitoring-health`, `packages.x86_64-linux.firewall-isolation`, `packages.x86_64-linux.admin-isolation`. 45-minute timeout, `fail-fast: false` | No. Runs after merge |
| `cache-warm.yml` | Manual | Builds and pushes all five host closures | No |
| `cachix-hygiene.yml` | Manual | Builds closures and runs `scripts/cachix-hygiene.sh` ([KG-02](KNOWN-GAPS.md#kg-02-cachix-hygienesh-runs-nix-store-gc)) | No |
| `edge-security.yml` | Daily 06:00, manual | `scripts/check-public-endpoints.sh` over `docs/public-endpoints.json`: status, HSTS, minimum TLS | No. Alerts only by failed run |
| `image-security.yml` | Weekly (Mon 04:47), manual | Trivy over three `:latest` images. Records the result | No |
| `dependency-triage.yml` | Weekly (Mon 06:00), manual | OSV scan with artifact; triage-template validation; credential-like content scan of triage records | No |
| `vulnerability-scanning.yml` | PR and push touching `flake.lock` or the workflow, weekly (Mon 04:17), manual | Reusable OSV scanner, `fail-on-vuln: true` | Probably only on lock changes |
| `updates.yml` | Weekly (Mon 09:00), manual | `nix flake update`, push `chore/flake-update`, open a PR with `GITHUB_TOKEN` | No ([Updates](UPDATES.md)) |
| `flakehub-publish-rolling.yml` | Push to `main` | Publishes `aljam/nixlab` to FlakeHub, public, rolling, with output paths | No. Fails while `flake.lock` lacks `pulsemeeter` ([KG-01](KNOWN-GAPS.md#kg-01-flakelock-is-missing-the-pulsemeeter-pin)) |

`ci.yml` and `security.yml` both start on every pull request. The `nix` job in `security.yml` does not use Cachix, so every run rebuilds all VM tests from the public caches and takes much longer than the evaluation-only job in `ci.yml`.

## Dependency automation

Two mechanisms touch dependencies and their scopes do not overlap: `updates.yml` owns `flake.lock`, Dependabot owns GitHub Actions versions.

| Tool | Config | Scope |
|---|---|---|
| `updates.yml` | `.github/workflows/updates.yml` | Weekly `nix flake update` pull request |
| Dependabot | `.github/dependabot.yml` | GitHub Actions versions, weekly, commit prefix `ci` |

## What CI validates

- Nix files are formatted (advisory), the flake evaluates, and every host evaluates with all assertions satisfied.
- Policy invariants listed in [Security](SECURITY.md#policy-assertions) hold at evaluation time.
- The SOPS policy scripts agree with `.sops.yaml`, the recipients embedded in each file, the Nix sources and the host authorisation map, without decrypting.
- On `main`, all five hosts build and their closures are cached.
- Public endpoints answer with HSTS and TLS 1.2 or newer, once a day.
- Secrets are not present in Git history (Gitleaks), actions are SHA-pinned, and SSH keys carry descriptive comments.

## Coverage limits

What no workflow validates, so reviewers have to:

| Gap | Why it matters |
|---|---|
| Pull requests never build a host | A PR can evaluate cleanly and still fail to build, for example a package that does not compile. `build-hosts` runs only after merge. The nightly upgrade pulls the tip of `main` without waiting for `build-hosts`, so the first real build of a broken commit can happen on the hosts at 04:00 (a failed build leaves the host on its current generation) |
| Nothing deploys to a real host | Activation, service start order, secret decryption with real keys and hardware interaction (GPUs, IPMI fans, ZFS) are untested. VM tests approximate service logic only |
| Several checks pass vacuously | `restic-replication` runs against a module enabled nowhere. Other checks only inspect hosts that enable a feature ([KG-30](KNOWN-GAPS.md#kg-30-coverage-limits)) |
| Modules that no host imports | `pgadmin` and `restic-replication` ([KG-29](KNOWN-GAPS.md#kg-29-orphan-modules-and-unregistered-tests)). Merged pull requests already removed `nix-builder`, `nix-hygiene`, `pawtunes`, `desktop-sync-monitoring` and `reboot-required` |
| Alert rules are checked for syntax and wiring, not for real metrics | The upstream DNS and DHCP alerts reference metrics nothing produces ([KG-20](KNOWN-GAPS.md#kg-20-alerts-that-cannot-fire)). `NixOSRevisionDrift` cannot fire because `expectedRevision` is empty |
| `docs/` links and anchors are not checked | No workflow validates Markdown links. See [`audits/documentation-links.md`](audits/documentation-links.md) |
| Public-endpoint expectations and Prometheus differ | The inventory allows 401 and 302 while the blackbox module accepts only 200 ([KG-36](KNOWN-GAPS.md#kg-36-blackbox-probes-accept-only-http-200)) |
| Container images are mutable and are scanned weekly only | A `:latest` update between scans reaches hosts unreviewed ([KG-25](KNOWN-GAPS.md#kg-25-mutable-container-image-tags)) |
| Branch protection and required checks are invisible | The repository cannot prove that any workflow blocks a merge ([KG-26](KNOWN-GAPS.md#kg-26-github-compromise-equals-fleet-root)) |
| Desktop and GPU behaviour | `navi` and `oryx` have no VM tests. The `inkling-inference` GPU path is untested according to PR [#925](https://github.com/aljam/nixlab/pull/925) |

## Add a test

1. Prefer an evaluation check for a policy rule and a VM test only for behaviour that needs a running service.
2. Put it in `tests/<name>.nix` and register it in `flake.nix` under `checks.x86_64-linux`. An unregistered file is dead code.
3. Make it fail when the property is absent. Confirm it fails once on a deliberately broken configuration, then restore. A check that inspects only hosts enabling a feature must say so, and ideally assert that at least one host enables it.
4. Use synthetic data and never read `secrets/*.yaml`.
5. Run `nix build -L .#checks.x86_64-linux.<name>` and `nix flake check --no-build`, then add the test to [Flake checks](#flake-checks) in the same pull request.
6. If the test should run nightly instead of on every pull request, add it as a package and to the `vm-tests.yml` matrix.
