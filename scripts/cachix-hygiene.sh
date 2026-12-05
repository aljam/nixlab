#!/usr/bin/env bash
# Report-only hygiene check for the Nix store paths that would be pushed to Cachix.
# This script never deletes store paths or cache entries.
set -euo pipefail

usage() {
  echo "usage: $0 CLOSURE_PATH..." >&2
  exit 2
}

if [[ $# -lt 1 ]]; then
  usage
fi

for closure in "$@"; do
  if [[ ! -e "$closure" ]]; then
    echo "error: closure does not exist: $closure" >&2
    exit 1
  fi
done

report_dir="${CACHIX_HYGIENE_REPORT_DIR:-.}/cachix-hygiene"
mkdir -p "$report_dir"

paths_file="$report_dir/paths.txt"
report_file="$report_dir/report.md"

: > "$paths_file"

for closure in "$@"; do
  nix path-info --recursive --json "$closure" \
    | jq -r '.[] | [.path, (.narSize // 0)] | @tsv' \
    >> "$paths_file"
done

sort -u -o "$paths_file" "$paths_file"

total_paths=$(wc -l < "$paths_file")
total_bytes=$(awk -F '\t' '{sum += $2} END {print sum + 0}' "$paths_file")
total_gib=$(awk -v bytes="$total_bytes" 'BEGIN {printf "%.2f", bytes / 1024 ** 3}')

{
  echo "# Cachix hygiene report"
  echo
  echo "Report-only check for the union of the supplied NixOS system closures."
  echo "No paths were deleted from the local Nix store or the Cachix cache."
  echo
  echo "## Summary"
  echo
  echo "- Closures checked: $#"
  echo "- Unique store paths: $total_paths"
  echo "- Total compressed NAR size: $total_gib GiB"
  echo
  echo "## Largest paths"
  echo
  echo "| Store path | NAR size |"
  echo "|---|---:|"
  sort -t $'\t' -k2,2nr "$paths_file" \
    | head -n 20 \
    | awk -F '\t' '{printf "| `%s` | %.2f MiB |\n", $1, $2 / 1024 ** 2}'
} > "$report_file"

# Report local store paths that are not part of any supplied closure. These are
# candidates for local garbage collection, not necessarily absent from Cachix.
find /nix/store -mindepth 1 -maxdepth 1 -type d -printf '%f\n' \
  | sort > "$report_dir/local-paths.txt"
cut -d '/' -f4- "$paths_file" \
  | sort -u > "$report_dir/closure-paths.txt"
comm -23 "$report_dir/local-paths.txt" "$report_dir/closure-paths.txt" \
  > "$report_dir/unreferenced-local-paths.txt"

unreferenced_count=$(wc -l < "$report_dir/unreferenced-local-paths.txt")

{
  echo
  echo "## Local-store candidates"
  echo
  echo "These paths are present in the local Nix store but are not reachable from"
  echo "the supplied closures. Review them before running \`nix store gc\`; they may"
  echo "still be referenced by another host, a development shell, or a running system."
  echo
  echo "- Unreferenced local paths: $unreferenced_count"
  echo
  echo "The complete list is available at \`cachix-hygiene/unreferenced-local-paths.txt\`."
} >> "$report_file"

echo "Report written to $report_file"
