# KG-02: Cachix hygiene report triggered `nix store gc`

## Finding

`scripts/cachix-hygiene.sh` described itself as report-only, but two Markdown
strings used unescaped backticks inside double quotes:

```bash
echo "Review them before running `nix store gc`; they may"
echo "The complete list is available at `cachix-hygiene/unreferenced-local-paths.txt`."
```

Bash performs command substitution inside double quotes. The first line
executed `nix store gc`; the second attempted to execute the report filename
as a command.

## Fix

Escape the backticks so Bash emits literal Markdown backticks:

```bash
echo "Review them before running \`nix store gc\`; they may"
echo "The complete list is available at \`cachix-hygiene/unreferenced-local-paths.txt\`."
```

No functional reporting behavior changed.

## Risk

Low. The change affects only report text and removes an unintended destructive
command from a script that may run on a workstation or host.

## Verification

- `bash -n scripts/cachix-hygiene.sh`
- Run the script against a test closure and inspect `report.md`
- Confirm that `nix store gc` is not invoked
- Confirm that the report contains literal `nix store gc` and
  `cachix-hygiene/unreferenced-local-paths.txt`

## Related work

KG-04, off-host Restic repositories, remains open. It is deferred until a
proper offsite backup server is available.
