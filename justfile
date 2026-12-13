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

# Go back one generation and switch to it (hosts re-upgrade from release at 04:00)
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

# How far release lags main, and the latest CI runs on main
release-status:
    git fetch --quiet origin
    @echo "main    $(git rev-parse --short origin/main)"
    @echo "release $(git rev-parse --short origin/release)"
    git --no-pager log --oneline origin/release..origin/main
    gh run list --workflow ci.yml --branch main --limit 3

# Optional date tag on the current release commit, e.g. release-2026.12.13 (pushes the tag)
release-tag:
    tag="release-$(date +%Y.%m.%d)"; \
    git fetch --quiet origin; \
    git tag -a "$tag" origin/release -m "$tag"; \
    git push origin "$tag"
