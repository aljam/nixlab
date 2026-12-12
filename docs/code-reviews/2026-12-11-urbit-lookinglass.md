# lookinglass on desktop hosts

## Goal

Expose `github:silrypboltec/jonabron#lookinglass` on the graphical hosts
`navi` and `oryx`, defaulting local ships to port `8181` and supporting the
hosted ship at `https://urbit.derezzed.info`.

## Findings

- The repository already declares the `jonabron` input in `flake.nix`, pointing
  at `github:silrypboltec/jonabron`. A second input for the same repository
  would duplicate the lock entry and violate DRY.
- A flake input URL does not take an output fragment. `#lookinglass` is an
  output selector used at build time, so the correct form is
  `inputs.jonabron.packages.x86_64-linux.lookinglass`.
- Upstream exposes `lookinglass` as an Electron desktop wrapper for Urbit web
  desks. It belongs in `desktopModules`, which is shared by `navi` and `oryx`,
  not in `modules/features/urbit.nix`, which is imported only by the headless
  `r730xd` host.
- `LOOKINGLASS_HTTP_PORT` sets the default port for Jumpstart, Boot and Attach.
  Setting it to `8181` matches the `r730xd` ship.
- Current lookinglass supports hosted ships through `Attach` -> "Or the address
  of a hosted Urbit". The address is probed at `/~/host` and the ship name is
  detected automatically.

## Change

- Add the package to the shared desktop module attrset in `flake.nix`.
- Set `LOOKINGLASS_HTTP_PORT = "8181"` in `modules/features/hyprland.nix`.

```nix
environment.sessionVariables = {
  NIXOS_OZONE_WL = "1";
  LOOKINGLASS_HTTP_PORT = "8181";
};
```

## Using the hosted ship

Start lookinglass, choose `Attach`, and enter this in the hosted-ship field:

```text
https://urbit.derezzed.info
```

Lookinglass probes `https://urbit.derezzed.info/~/host` and should display
`~hasdun-sartec`. The URL uses HTTPS on port 443; `8181` remains the local
Urbit HTTP port used by `r730xd` behind the proxy.

## Risk

- `lookinglass` pulls in Electron and the `sovbus` Urbit build, increasing the
  desktop closure size.
- The `jonabron` lock entry must be refreshed to a revision that includes
  remote URL support before this builds. The current lock predates lookinglass.
- Remote attach depends on `https://urbit.derezzed.info/~/host` being reachable
  and returning the ship name without a redirect.

## Validation

- `nix fmt`
- `nix flake check --no-build`
- `nix build .#nixosConfigurations.navi.config.system.build.toplevel`
- `nix build .#nixosConfigurations.oryx.config.system.build.toplevel`
