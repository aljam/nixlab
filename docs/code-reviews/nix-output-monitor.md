# Code review: add nix-output-monitor to baseline packages

## Scope

Add `pkgs.nix-output-monitor` (`nom`) to `environment.systemPackages` in
`modules/roles/common.nix`. This is the single baseline list shared by every
host in the flake, so all hosts get the tool without per-host edits.

## Review lens

- **Security:** No services enabled, no firewall ports opened, no secrets
  touched. `nom` is a build-output formatter that wraps existing `nix`/`nixos-rebuild`
  commands; it grants no new privilege.
- **KISS:** One added package entry. No new module, option, or abstraction.
- **DRY:** Reuses the existing baseline package list rather than duplicating the
  entry per host.

## Impact

- Rebuilds gain an extra package on every host; it is cached by nixpkgs so the
  closure cost is small.
- Purely additive and reversible: removing the one line restores prior state.

## Verification

- `nix flake check --no-build`
- `nix build .#nixosConfigurations.<host>.config.system.build.toplevel`
- `nix fmt`

## Usage

After deploy, run builds through `nom`, e.g. `nom build .#nixosConfigurations.<host>.config.system.build.toplevel`
or `nom build --flake .#<host>`.
