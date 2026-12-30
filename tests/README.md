# Tests

NixOS VM tests, evaluation checks and fixtures for the nixlab flake. The authoritative inventory, CI behaviour and coverage limits are in [`docs/TESTING-AND-CI.md`](../docs/TESTING-AND-CI.md). This file only explains how the directory is organised.

## Run

```bash
# Everything that is registered as a check (builds every VM test; slow)
nix flake check --show-trace

# Evaluation only, nothing built
nix flake check --no-build --print-build-logs

# One check or VM test, with its log
nix build -L .#checks.x86_64-linux.<name>

# Packages that only the nightly workflow builds
nix build -L .#firewall-isolation
nix build -L .#admin-isolation
```

`nix build` on a `runNixOSTest` derivation runs the test. VM tests need `/dev/kvm` to be reasonably fast. `nix flake check` builds VM tests too: `security.yml` runs it on every pull request.

## Layout

| Path | Contents |
|---|---|
| `*.nix` | One check or test per file. `tests/default.nix` registers every regular `.nix` file here except the skipped names |
| `*-restore-drill.nix` | VM restore drills using synthetic data |
| `runtime-isolation.nix` | Shared source for `checks.monitoring-health`, `checks.postgresql-auth` and `packages.admin-isolation` |
| `firewall.nix` | Source for `packages.firewall-isolation` |
| `loki-firewall-rule.nix` | Evaluation check `loki-firewall-rule`. Added by [#915](https://github.com/aljam/nixlab/pull/915) |
| `sops-recovery-check.py` | Static helper for the `sops-recovery` check. Reads `.sops.yaml` and the encrypted files under `secrets/` as inputs and checks metadata only. Does not decrypt anything |
| `fixtures/deploy/` | Stub commands for `deploy-behavior` |
| `fixtures/upgrade-rollback/` | Stub commands for `upgrade-rollback` |

## Unregistered files

No unregistered test files remain. `audit-runtime-validation.nix` was deleted: it asserted audit watch rules and `/usr/bin/sudo` that `modules/features/audit-logging.nix` never defines, so it could not have passed. Merged pull request [#940](https://github.com/aljam/nixlab/pull/940) registered `host-baseline` and repaired its test. Pull requests [#936](https://github.com/aljam/nixlab/pull/936), [#937](https://github.com/aljam/nixlab/pull/937) and [#938](https://github.com/aljam/nixlab/pull/938) already removed five other unregistered files (`haproxy-observability.nix`, `loki-firewall.nix`, `postgres-dump-verification.nix`, `postgres-dump-verification-script.nix`, `reboot-required.nix`).

## Adding a test

See [Add a test](../docs/TESTING-AND-CI.md#add-a-test). Add the file under `tests/`, make it fail when the property is absent, use synthetic data, and never read `secrets/`.
