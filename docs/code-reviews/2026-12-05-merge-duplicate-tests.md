# Code review: duplicate tests (2026-12-05)

Revision reviewed: `ddf9afe` (`main`, "fix(opencode): disable the response-header timeout for Inkling (#975)").

Review order follows `AGENTS.md`: security first, then KISS, then DRY. One concern: three pairs of checks test the
same thing, and two of them boot a VM each.

## Summary

| ID | Severity | Type | Title | Status |
| --- | --- | --- | --- | --- |
| F1 | LOW | Duplicate VM test | `media-stack-restore-drill` repeats `sonarr-radarr-restore-drill` | Removed in this PR |
| F2 | LOW | Duplicate VM test | `tailscale-observability-vm` has the same node as `tailscale-health` | Merged in this PR |
| F3 | LOW | Split check | `deploy-guard` and `deploy-behavior` check the same scripts | Merged in this PR |
| F4 | LOW | Misleading documentation | `service-recovery-matrix.md` credits the media-stack drill with Recyclarr and Autobrr | Corrected in this PR |

## F1. `media-stack-restore-drill` is a weaker copy

- Evidence: both tests run one VM named `media` with Radarr and Sonarr, and have the same six subtests in the same
  order. `diff` shows two real differences. The media-stack test checks `/ping`; the sonarr-radarr test reads each
  API key from `config.xml` and calls `/api/v3/system/status` with it. The sonarr-radarr test also fixes the group
  permissions of the shared backup directory.
- Fix: delete `tests/media-stack-restore-drill.nix` and its `flake.nix` entry. `sonarr-radarr-restore-drill` keeps
  every assertion the removed test made, and more. One VM boot fewer on every `nix flake check`.

## F2. Two VMs, one node

- Evidence: `tests/tailscale-health.nix` and `tests/tailscale-observability-vm.nix` declare identical nodes. The
  first inspects the unit files; the second starts the service and reads the metrics file.
- Fix: move the second test's three subtests into `tailscale-health`. Nothing is dropped, and one VM boot fewer.
  The static `tailscale-observability` check stays: it needs no VM.

## F3. Two checks for the deploy scripts

- Evidence: `deploy-guard` greps the `deploy` and `deploy-plan` scripts; `deploy-behavior` runs `deploy` against
  stubs. Both are cheap `runCommand` checks of the same two derivations.
- Fix: one `deploy-behavior` check that runs the greps first and the fixture run second. `deploy-plan` is now an
  argument of that check.

## F4. The matrix credited a drill for services it does not start

- Evidence: `media-stack-restore-drill` starts Radarr and Sonarr only. `service-recovery-matrix.md` listed it as
  evidence for Recyclarr and Autobrr too.
- Fix: Radarr and Sonarr point at `sonarr-radarr-restore-drill`. Recyclarr and Autobrr point at the media-stack
  recovery matrix, which already covers them in the second table of that page. The `Covered` status is unchanged.

## Not changed

- The four monitoring restore drills (Alertmanager, Grafana, Loki, Prometheus) and the Servarr family could share one
  VM each. That rewrites test logic that I cannot run without KVM, so it is left for a PR that can be tested.
- `nix-gc-policy` and `nix-gc-observability` use different nodes, so merging them saves no VM.
- Dated reviews that mention `deploy-guard` are records of what was written then and are left as is.

## Validation

- `nix build .#checks.x86_64-linux.deploy-behavior` passes, so the merged check still passes against the real scripts.
- `tailscale-health` and `sonarr-radarr-restore-drill` evaluate to VM-test derivations. They were not run: the review
  sandbox has no `/dev/kvm`.
- `nix eval .#checks.x86_64-linux --apply 'x: builtins.length (builtins.attrNames x)'` returns 48 (was 51). The counts
  in `FLAKE.md`, `ARCHITECTURE.md`, `GETTING-STARTED.md` and `TESTING-AND-CI.md` said 50, 50, 50 and 51 and are now
  all 48.
- Every relative link and anchor in the changed docs resolves.

## Rollback

Revert the squash commit. The deleted files return unchanged.
