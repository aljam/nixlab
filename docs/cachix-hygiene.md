# Cachix hygiene

This is a **report-only** workflow for reviewing the Nix store paths covered by
the repository's host system closures. It does not delete paths from the local
Nix store or from the Cachix cache.

Run it from GitHub Actions with **Cachix hygiene** → **Run workflow**.

## What it reports

The workflow builds the system closures for every configured host:

- `navi`
- `oryx`
- `r730`
- `r730xd`
- `r820`

It then produces:

- The union of unique store paths across all host closures.
- Total compressed NAR size.
- The 20 largest paths.
- Local store paths that are not reachable from any supplied closure.

The report and path lists are uploaded as the `cachix-hygiene-report` artifact.

## Interpreting results

`unreferenced-local-paths.txt` contains paths that are not part of the current
host closures. They are **not automatically safe to delete**:

- A path may belong to a development shell.
- A path may be needed by an old system generation.
- A path may be referenced by a running service or an uncommitted local change.
- The workflow runs in GitHub Actions, so its local-store comparison is only
  useful for understanding the closure union, not for garbage collecting a
  homelab host.

For an individual host, run the script locally after building that host:

```bash
nix build \
  --no-link \
  --print-out-paths \
  ".#nixosConfigurations.navi.config.system.build.toplevel"
./scripts/cachix-hygiene.sh <closure-path>
```

## Deliberate limitations

This workflow intentionally does not:

- Push anything to Cachix.
- Delete Cachix objects.
- Run `nix store gc`.
- Treat unreferenced local paths as garbage.

A future change may add a separate, explicitly approved retention policy after
the baseline reports establish which paths are genuinely stale.
