# lookinglass on desktop hosts

## Goal

Expose `github:silrypboltec/jonabron#lookinglass` on the graphical hosts
`navi` and `oryx`.

## Findings

- The repository already declares the `jonabron` input in `flake.nix`, pointing
  at `github:silrypboltec/jonabron`. A second input for the same repository
  would duplicate the lock entry and violate DRY.
- A flake input URL does not take an output fragment. `#lookinglass` is an
  output selector used at build time, so the correct form is
  `inputs.jonabron.packages.x86_64-linux.lookinglass`.
- Upstream exposes `lookinglass` as an Electron desktop wrapper for local Urbit
  desks. It belongs in `desktopModules`, which is shared by `navi` and `oryx`,
  not in `modules/features/urbit.nix`, which is imported only by the headless
  `r730xd` host.
- The change adds no service, port, secret, or privilege. It only adds a package
  to the desktop system closure.

## Change

Add the package to the shared desktop module attrset in `flake.nix`:

```nix
environment.systemPackages = [
  inputs.jonabron.packages.x86_64-linux.lookinglass
];
```

No `flake.nix` input or `flake.lock` change is needed because the `jonabron`
input is already pinned.

## Risk

- `lookinglass` pulls in Electron and the `sovbus` Urbit build, increasing the
  desktop closure size.
- The app expects a local Urbit desk. Desktop hosts do not run the Urbit service;
  `urbit.nix` remains on `r730xd`, so remote access may need a proxy or tunnel.

## Validation

- `nix fmt`
- `nix flake check --no-build`
- `nix build .#nixosConfigurations.navi.config.system.build.toplevel`
- `nix build .#nixosConfigurations.oryx.config.system.build.toplevel`
