# Cachix hygiene

This workflow reviews the Nix store paths covered by the repository's host
system closures. It is intended to be report-only: it does not push to Cachix
and does not delete objects from the Cachix cache.

> **Known defect: it is not purely report-only.** `scripts/cachix-hygiene.sh`
> has backticks inside two double-quoted `echo` strings (lines 79 and 84). The
> shell treats them as command substitution, so `nix store gc` runs whenever
> the report is written, and the second pair tries to execute
> `cachix-hygiene/unreferenced-local-paths.txt`. On the GitHub-hosted runner
> the store is ephemeral, so the workflow is harmless there. On any machine
> whose store you care about, running the script garbage-collects it. See
> [KG-02](KNOWN-GAPS.md#kg-02-cachix-hygienesh-runs-nix-store-gc).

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

Do not run `scripts/cachix-hygiene.sh` on a workstation or server until the
defect above is fixed. Running it executes `nix store gc` on that machine,
which deletes every store path that no GC root references, including paths you
may have built on purpose. To see which paths a single host closure contains
without that risk, use read-only commands:

```bash
nix build --no-link --print-out-paths \
  ".#nixosConfigurations.navi.config.system.build.toplevel"
nix path-info --recursive --closure-size <closure-path> | sort -k2 -n | tail -n 20
```

The workflow's host list is hard-coded in `cachix-hygiene.yml`
([KG-28](KNOWN-GAPS.md#kg-28-hard-coded-host-lists)).

## Deliberate limitations

This workflow intentionally does not:

- Push anything to Cachix.
- Delete Cachix objects.
- Run `nix store gc` by design. It currently does so through the defect above.
- Treat unreferenced local paths as garbage.

A future change may add a separate, explicitly approved retention policy after
the baseline reports establish which paths are genuinely stale.
