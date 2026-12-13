# Flake workflow: aliases, updates, releases

Short guide to the day-to-day commands and how a change reaches the hosts. Details live in
[Updates](UPDATES.md), [Deployment](DEPLOYMENT.md) and [Flake update automation](FLAKE-UPDATE-AUTOMATION.md).

## Commands (`justfile`)

Run `just` for the list. The host defaults to the machine you are on. In fish, `nrs`, `nrb`, `nrt`, `nrd`,
`nrbld`, `nrdiff` and `nrup` expand to `just switch`, `boot`, `test`, `dry`, `build`, `diff` and `update`.

| Task | Command |
| --- | --- |
| Rebuild, switch / next boot / trial until reboot / dry run | `just switch`, `just boot`, `just test`, `just dry` |
| Build or diff a host (nvd) without activating | `just build [host]`, `just diff [host]` |
| Update inputs and see what changes | `just update [input...]` |
| Roll back / list generations | `just rollback`, `just generations` |
| Run the fleet GC policy now | `just gc` |
| Check the flake / format | `just check`, `just fmt` |
| Operator-push deploy (servers) | `just deploy-plan [host...]`, `just deploy [host...]` |
| Release branch state / optional date tag | `just release-status`, `just release-tag` |

## Release flow

1. Work on a branch, try it with `just test`, open a PR. CI evaluates and checks it.
2. Merge to `main`. CI builds every host. When `summary` passes, the `promote` job fast-forwards `release`
   to that commit (`.github/workflows/ci.yml`). A commit that does not build never becomes `release`.
3. Every host's `system.autoUpgrade` follows `github:Aljam/nixlab/release` at 04:00 (no reboot).
4. Weekly, `updates.yml` opens the `flake.lock` PR. It goes through the same path, so a lock update that
   breaks a host build is never delivered.

Rollback: `just rollback` on the host is temporary, because the next nightly run rebuilds from `release`. Revert on
`main` and let CI promote the revert.

## Notes and options not applied

- Channels: `nixpkgs` is `nixos-unstable`. `nixpkgs-stable` is still `nixos-25.11`, which is end of life; `nixos-26.11`
  (released 2026-12-03, supported to 2027-06-30) is current. Switching it is `nixpkgs-stable.url` plus `nix flake lock`;
  today it only feeds `stablePackages.lutris`.
- Desktops could use `system.autoUpgrade.operation = "boot"` so a nightly run stages the update for the next boot
  instead of switching a live Hyprland session.
- `flake.lock` carries about twenty nixpkgs copies because most inputs have no `inputs.nixpkgs.follows`. Add it for
  `home-manager`, `sops-nix`, `disko`, `lanzaboote`, `nur` and `nix-minecraft`; leave `hyprland` and `llama-cpp`
  alone so their binary caches still hit. This changes closures, so do it as its own PR.
- A `CI gate` job (fails on any failed or cancelled job) as the single required check would also let the lock-update PR
  wait for host builds before auto-merge. With `release` in place this is optional.
- `updates.yml` already does what `DeterminateSystems/update-flake-lock` does (branch, PR, auto-merge) with a GitHub App
  token, so it was not replaced.
- Unreferenced files found: `users/aljam/modules/desktop/{fish,hyprland-rice,hyprland-plugin-override}.nix` and
  `tests/audit-runtime-validation.nix`. The `flake.lock` still has a `sekka` node that `nix flake update` will prune.
