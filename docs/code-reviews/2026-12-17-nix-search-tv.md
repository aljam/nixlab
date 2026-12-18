# Add nix-search-tv and ns fuzzy-search helper

Date: 2026-12-17

## Scope

- `users/aljam/modules/core/packages.nix`: add `nix-search-tv` and an `ns` wrapper
  that runs nix-search-tv's bundled nixpkgs fzf integration.

## Why

`nix-search-tv` fuzzily searches nixpkgs packages, NixOS options, and Home Manager
options. It does not search on its own; it pipes results into a fuzzy finder. `fzf` is
already provided by `users/aljam/modules/core/shell.nix`, so it is not re-added here.
The upstream `nixpkgs.sh` script adds shortcuts (search only nixpkgs or Home Manager,
jump to source/homepage) and is exposed here as `ns`.

`nixard` was considered but is not packaged in nixpkgs, so adding it would require a
custom derivation. Left out to keep the change build-safe.

## Review

- KISS: one package plus one wrapper; no flake inputs or overlays.
- DRY: reuses the existing `fzf` from `shell.nix`; no duplicate package entry.
- Security: read-only CLI tooling; no secrets, services, or permissions.
- `ns` reads `${pkgs.nix-search-tv.src}/nixpkgs.sh`, which ships with the packaged source.

## Verification

- `nix flake check --no-build`
- Rebuild the Home Manager profile; run `ns`, type a package name, and confirm results
  appear in the fzf preview.

## Rollback

- Remove `nix-search-tv` and `ns` from `home.packages`.
