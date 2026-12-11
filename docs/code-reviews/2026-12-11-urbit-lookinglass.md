# lookinglass on desktop hosts

## Goal

Expose `github:silrypboltec/jonabron#lookinglass` on the graphical hosts
`navi` and `oryx`, defaulting to the Urbit HTTP port `8181`.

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
- `LOOKINGLASS_HTTP_PORT` sets the port used for Jumpstart, Boot and the default
  Attach port. Setting it to `8181` matches the `r730xd` ship.
- Upstream only accepts `localhost`, `127.0.0.1` and `[::1]` URLs. It cannot be
  pointed directly at `https://urbit.derezzed.info` without an upstream change.

## Change

- Add the package to the shared desktop module attrset in `flake.nix`.
- Set `LOOKINGLASS_HTTP_PORT = "8181"` in `modules/features/hyprland.nix`.

```nix
environment.sessionVariables = {
  NIXOS_OZONE_WL = "1";
  LOOKINGLASS_HTTP_PORT = "8181";
};
```

No `flake.nix` input or `flake.lock` change is needed because the `jonabron`
input is already pinned.

## Using the r730xd ship

`lookinglass` only talks to a local HTTP port. Forward the server's Urbit port to
 the desktop, then use `Attach` with port `8181`:

```bash
ssh -N -L 8181:localhost:8181 aljam@r730xd
```

Lookinglass probes `http://localhost:8181/~/host` and will show the ship name it
finds, which should be `~hasdun-sartec`. The public
`https://urbit.derezzed.info` hostname is only for browser access; lookinglass
does not use it.

## Risk

- `lookinglass` pulls in Electron and the `sovbus` Urbit build, increasing the
  desktop closure size.
- The SSH tunnel must be running before `Attach` or the app checks will report
  the ship offline.
- Pointing lookinglass at the public HTTPS hostname would require changing its
  localhost-only URL validation upstream.

## Validation

- `nix fmt`
- `nix flake check --no-build`
- `nix build .#nixosConfigurations.navi.config.system.build.toplevel`
- `nix build .#nixosConfigurations.oryx.config.system.build.toplevel`
