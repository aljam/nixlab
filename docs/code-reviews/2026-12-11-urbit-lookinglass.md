# lookinglass in urbit.nix

## Goal

Expose `github:silrypboltec/jonabron#lookinglass` on the host that runs the
Urbit service by adding it to `modules/features/urbit.nix`.

## Findings

- The repository already declares the `jonabron` input in `flake.nix`, pointing
  at `github:silrypboltec/jonabron`. A second input for the same repository
  would duplicate the lock entry and violate DRY.
- A flake input URL does not take an output fragment. `#lookinglass` is an
  output selector used at build time, so the correct form is
  `inputs.jonabron.packages.x86_64-linux.lookinglass`.
- Upstream exposes `lookinglass` as an Electron desktop wrapper for local Urbit
  desks. `modules/features/urbit.nix` is imported only by the headless `r730xd`
  host, so the package will build and install but cannot open a window there.
- The change adds no service, port, secret, or privilege. It only adds a package
  to the system closure.

## Change

Add the package to `environment.systemPackages` in
`modules/features/urbit.nix`:

```nix
environment.systemPackages = [
  inputs.jonabron.packages.x86_64-linux.lookinglass
];
```

No `flake.nix` or `flake.lock` change is needed because the `jonabron` input is
already pinned.

## Risk

- `lookinglass` pulls in Electron and the `sovbus` Urbit build, increasing the
  `r730xd` closure size.
- The package is not useful without a graphical session. If the intent is to run
  it on `navi` or `oryx`, move the package to the desktop module set instead.

## Validation

- `nix fmt`
- `nix flake check --no-build`
- `nix build .#nixosConfigurations.r730xd.config.system.build.toplevel`
