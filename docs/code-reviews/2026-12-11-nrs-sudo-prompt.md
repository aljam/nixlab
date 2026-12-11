# Code review: authenticate sudo before nom-piped rebuilds

## Scope

Add `sudo -v` before the `sudo nixos-rebuild` pipeline in the `nrs`, `nrb`,
`nrt`, and `nrd` Fish functions in `users/aljam/modules/core/shell.nix`.

## Problem

`nom` waits 25 seconds for input, then prints:

```
nom hasn't detected any input. Have you redirected nix-build stderr into nom?
```

When `sudo` needs a password, it prompts on the terminal rather than through the
`2>&1 | nom` pipe. `nom` receives nothing while sudo waits, so the timeout fires
before the rebuild starts.

## Review lens

- **Security:** No privilege change. `sudo -v` only refreshes the existing sudo
timestamp; `nixos-rebuild` still runs through sudo with the same arguments.
- **KISS:** One added command per rebuild function. No helper, wrapper, or new
  module.
- **DRY:** The same guard is applied to the four functions that call
  `sudo nixos-rebuild`. `nrbld` is unchanged because it does not use sudo.

## Impact

- The user may be prompted for a password before `nom` starts, which is the
  intended behavior.
- If the sudo timestamp is already valid, `sudo -v` is a no-op.
- Purely additive and reversible.

## Verification

- `nix flake check --no-build`
- `nix build .#nixosConfigurations.<host>.config.system.build.toplevel`
- `nix fmt`
- In a fresh Fish shell: `nrs` should prompt for sudo first, then stream the
  rebuild through `nom` without the 25-second no-input warning.
