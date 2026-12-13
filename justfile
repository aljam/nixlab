# Everyday commands for this flake. `just` lists them; run from anywhere in the repo.
# Host defaults to the machine you are on: `just switch` or `just switch r730`.
# The fish abbreviations nrs / nrb / nrt / nrd / nrbld (users/aljam/modules/core/shell.nix)
# expand to these recipes.

set shell := ["bash", "-euo", "pipefail", "-c"]

host := `hostname`

[private]
default:
    @just --list --unsorted

# Rebuild and switch to the new generation (needs sudo)
switch h=host: (_rebuild "switch" h)

# Rebuild and activate until the next reboot only (non-persistent trial)
test h=host: (_rebuild "test" h)

# Rebuild and make it the next boot entry without switching
boot h=host: (_rebuild "boot" h)

# Show what a switch would restart without activating anything
dry h=host: (_rebuild "dry-activate" h)

[private]
_rebuild op h:
    sudo -v
    sudo nixos-rebuild {{op}} --flake ".#{{h}}" --log-format internal-json -v |& nom --json

# Build a host closure without activating it
build h=host:
    nom build --no-link ".#nixosConfigurations.{{h}}.config.system.build.toplevel"

# Build a host and diff it against what is running now (package-level, via nvd)
diff h=host:
    out="$(nom build --no-link --print-out-paths ".#nixosConfigurations.{{h}}.config.system.build.toplevel")"; \
    nvd diff /run/current-system "$out"

# Update flake inputs (all, or only the ones you name), then show the diff
update *inputs:
    nix flake update {{inputs}}
    git --no-pager diff --stat -- flake.lock
    just diff

# Go back one generation and switch to it (hosts re-upgrade from main at 04:00)
rollback:
    sudo nixos-rebuild switch --rollback

# List system generations
generations:
    nix-env -p /nix/var/nix/profiles/system --list-generations

# Run the fleet GC policy now (modules/features/nix-gc)
gc:
    sudo systemctl start nixlab-nix-gc.service

# Cheap checks: evaluate everything, build nothing. Same as CI's first step.
check:
    nix flake check --no-build --show-trace

# Format Nix files
fmt:
    nix fmt

# Dry run of an operator-push deploy (r820, r730, r730xd by default)
deploy-plan *hosts:
    nix run .#deploy-plan -- {{hosts}}

# Operator-push deploy of origin/main to servers (clean tree, HEAD == origin/main)
deploy *hosts:
    nix run .#deploy -- {{hosts}}

# Update flake inputs on a new branch from origin/main and open a PR with the nvd diff
update-pr *inputs:
    #!/usr/bin/env bash
    set -euo pipefail
    if [ -n "$(git status --porcelain)" ]; then
      echo "Refusing: working tree is dirty. Commit or stash first." >&2
      exit 1
    fi
    start="$(git symbolic-ref --short -q HEAD || git rev-parse HEAD)"
    git fetch --quiet origin
    date="$(date +%Y-%m-%d)"
    branch="flake-update-$date"
    n=2
    while git show-ref --quiet "refs/heads/$branch" || git show-ref --quiet "refs/remotes/origin/$branch"; do
      branch="flake-update-$date-$n"
      n=$((n + 1))
    done
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT
    git switch --quiet -c "$branch" origin/main
    trap 'git switch --quiet "$start"; rm -rf "$tmp"' EXIT
    nix flake update {{inputs}}
    if git diff --quiet -- flake.lock; then
      echo "flake.lock is already up to date; no PR opened."
      git switch --quiet "$start"
      git branch -D "$branch" >/dev/null
      exit 0
    fi
    git add flake.lock
    git commit --quiet -m "flake.lock: update $date"
    if out="$(nix build --no-link --print-out-paths ".#nixosConfigurations.$(hostname).config.system.build.toplevel" 2>"$tmp/build.log")"; then
      nvd_out="$(nvd diff /run/current-system "$out" 2>&1)"
    else
      nvd_out="BUILD FAILED for $(hostname); see the CI run on this PR."
      tail -n 20 "$tmp/build.log" >&2
    fi
    {
      echo "Manual flake input update."
      echo
      echo "<details><summary>Changed inputs</summary>"
      echo
      echo '```'
      git diff origin/main -- flake.lock | grep -E '^[-+] ' | grep -E '"(url|ref|rev)"' | head -n 200 || true
      echo '```'
      echo
      echo "</details>"
      echo
      echo "<details><summary>nvd diff ($(hostname))</summary>"
      echo
      echo '```'
      echo "$nvd_out"
      echo '```'
      echo
      echo "</details>"
    } > "$tmp/pr-body.md"
    git push --quiet -u origin "$branch"
    gh pr create --base main --head "$branch" --title "flake.lock: update $date" --body-file "$tmp/pr-body.md"
