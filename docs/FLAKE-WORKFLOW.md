# Flake workflow: everyday commands

Short guide to the day-to-day commands. Details live in [Updates](UPDATES.md), [Deployment](DEPLOYMENT.md)
and [Flake update automation](FLAKE-UPDATE-AUTOMATION.md).

## Commands (`justfile`)

Run `just` for the list. The host defaults to the machine you are on. In fish, `nrs`, `nrb`, `nrt`, `nrd`,
`nrbld`, `nrdiff` and `nrup` expand to `just switch`, `boot`, `test`, `dry`, `build`, `diff` and `update`.

| Task | Command |
| --- | --- |
| Rebuild, switch / next boot / trial until reboot / dry run | `just switch`, `just boot`, `just test`, `just dry` |
| Build or diff a host (nvd) without activating | `just build [host]`, `just diff [host]` |
| Update inputs and see what changes | `just update [input...]` |
| Update inputs on a new branch and open a PR | `just update-pr [input...]` (`nrpr`) |
| Roll back / list generations | `just rollback`, `just generations` |
| Run the fleet GC policy now | `just gc` |
| Check the flake / format | `just check`, `just fmt` |
| Operator-push deploy (servers) | `just deploy-plan [host...]`, `just deploy [host...]` |

Hosts upgrade from `main` nightly at 04:00 through `system.autoUpgrade` (no reboot). Rolling a host back with
`just rollback` is temporary, because the next nightly run rebuilds from `main`; revert on `main` as well.

## Notes and options not applied

- Channels: `nixpkgs` is `nixos-unstable`. `nixpkgs-stable` is still `nixos-25.11`, which is end of life; `nixos-26.11`
  (released 2026-12-03, supported to 2027-06-30) is current. Switching it is `nixpkgs-stable.url` plus `nix flake lock`;
  today it only feeds `stablePackages.lutris`.
- Desktops could use `system.autoUpgrade.operation = "boot"` so a nightly run stages the update for the next boot
  instead of switching a live Hyprland session.
- `flake.lock` carries about twenty nixpkgs copies because most inputs have no `inputs.nixpkgs.follows`. Add it for
  `home-manager`, `sops-nix`, `disko`, `lanzaboote`, `nur` and `nix-minecraft`; leave `hyprland` and `llama-cpp`
  alone so their binary caches still hit. This changes closures, so do it as its own PR.
- `updates.yml` already does what `DeterminateSystems/update-flake-lock` does (branch, PR, auto-merge) with a GitHub App
  token, so it was not replaced.
- Unreferenced files found (all since deleted): `users/aljam/modules/desktop/{fish,hyprland-rice,hyprland-plugin-override}.nix` and
  `tests/audit-runtime-validation.nix` (since deleted). The `flake.lock` still has a `sekka` node that `nix flake update` will prune.
