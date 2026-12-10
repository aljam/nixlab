# FlakeHub publish lockfile failure

Date: 2026-12-10

## Symptom

The `Publish every Git push to main to FlakeHub` workflow failed in
`DeterminateSystems/flakehub-push` with:

```text
failed to evaluate all system attrs of the flake
nix flake metadata --json --no-update-lock-file ...
flake ... requires lock file changes but they're not allowed due to '--no-update-lock-file'
```

The preceding weekly `nix flake update` workflow had already merged successfully,
so the root `flake.lock` was current. The failure was in the pinned publisher, not
in the update PR.

## Root cause

The workflow pinned `DeterminateSystems/flakehub-push` at
`75ba70a1cfa482468a799004d6f7f53033a2f3c8` (the old `0.1.0` action). That release
uses an older flake evaluation path and rejects the repository lockfile while
running `nix flake metadata --no-update-lock-file`. FlakeHub Push v7 (released
2026-09-09) refreshes the action's Nix and flake-schema handling, including the
metadata/output collection path that produced this error.

## Change

Pin `DeterminateSystems/flakehub-push` to the v7 tag commit:

```yaml
- uses: "DeterminateSystems/flakehub-push@e001ee821cdb763ef120c01f1048bfb2f938bb9c" # v7
```

No flake inputs, host configuration, or secrets change. The existing OIDC
permissions (`id-token: write`, `contents: read`) remain unchanged.

## KISS / DRY / security review

- KISS: one action pin changes; no new workflow steps or scripts.
- DRY: the existing single publish workflow remains the only FlakeHub path.
- Security: the action stays pinned to an immutable commit SHA rather than a
  moving tag. No new permissions or credentials are introduced.

## Verification

1. Merge the change and let the push-to-main workflow run.
2. Confirm the `flakehub-publish` job evaluates the flake and publishes the
   rolling release.
3. If the failure persists, capture the full `nix flake metadata` stderr from the
   job; that would indicate a lockfile content problem rather than the action.

## Rollback

Revert the action pin to the previous SHA. This only affects publishing to
FlakeHub; host deployment and `system.autoUpgrade` are unaffected.
