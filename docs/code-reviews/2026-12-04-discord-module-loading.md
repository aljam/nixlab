# Code review: Discord fails to start with `Cannot find module 'discord_desktop_core'`

## Scope

Discord on `navi` and `oryx` (installed through `users/aljam/modules/desktop/apps.nix`) shows "A fatal Javascript error occured" and exits at launch:

```text
Error: Cannot find module 'discord_desktop_core'
Require stack:
- /nix/store/zmhq2vjwj7y2y9z475ihrrdzbfz3f6r6-discord-unwrapped-1.0.171/opt/Discord/resources/app.asar/bundle.js
```

## Root cause

- Discord 1.0.170 and later removed the legacy module updater. The new host only loads `discord_desktop_core` from a local path when `resources/build_info.json` sets `localModulesRoot`, and it only skips its own updater when `disableUpdater` is set (`registerLocalModulePaths` in `app.asar`). The nixpkgs derivation set neither, so the host looked for modules in a place that never exists on NixOS.
- The nixpkgs `discord` 1.0.171 package is affected on `nixos-unstable` ([NixOS/nixpkgs#587050](https://github.com/NixOS/nixpkgs/issues/587050)).
- The upstream fix is [NixOS/nixpkgs#596428](https://github.com/NixOS/nixpkgs/pull/596428), merged to `master` on 2026-12-02. It is not in `nixos-unstable` yet: the channel head is still `c555305` (2026-12-01), which is exactly the revision locked in `flake.lock`. Updating `flake.lock` does not fix this until the channel advances.
- The store path in the error (`zmhq2vjw…-discord-unwrapped-1.0.171`) is the unpatched build of the locked nixpkgs, confirmed by building it.

## Options considered

| Option | Verdict |
|---|---|
| Bump `nixpkgs` in `flake.lock` | Does not help: `nixos-unstable` has no fix yet. Also a large, unrelated change for every host. |
| Use `stablePackages.discord` (25.11) | Older client; Discord can refuse outdated clients. Another package source to maintain. |
| Delete `~/.config/discord/*/modules` | Not the cause here. The module tree is in the Nix store; the host is not told to use it. |
| Override `unwrappedDiscord` with the `build_info.json` patch from the upstream PR | Chosen. Same change as upstream, local to one file, easy to delete. |

## Change

`users/aljam/modules/desktop/apps.nix` shadows `pkgs.discord` with a copy whose unwrapped package adds two keys to `build_info.json` after install:

- `disableUpdater: true`
- `localModulesRoot: <store path>/opt/Discord/modules`

This is the `postInstall` step from #596428, applied through the `unwrappedDiscord` override that the nixpkgs package already exposes. The upstream PR also drops the wrapper's `stageModules` and `disableBreakingUpdates` steps. They are left in place here because they are harmless once `localModulesRoot` is set, and keeping them keeps the override to one concern.

## Security and operational review

- No new network exposure, services, ports or secrets.
- The patch only rewrites a JSON file inside Discord's own store output at build time. `jq` is a build-time input only.
- `disableUpdater` stops Discord trying to download and run modules at runtime, which is the safer behaviour on a read-only store.
- Affects the two hosts that import the desktop apps module (`navi`, `oryx`). Servers are unchanged.
- Discord moves to a new store path and rebuilds locally (unfree, not in the binary cache). The download is the Discord distro tarball only.

## Validation

Run on the locked nixpkgs (`c555305`):

- Built the unpatched `discord-unwrapped-1.0.171`: `build_info.json` has no `localModulesRoot`.
- Built the patched package: `build_info.json` has `disableUpdater: true` and `localModulesRoot` pointing at the package's own `modules` directory, which contains `discord_desktop_core`.
- Evaluated `navi`'s `home.packages` and built its `discord` wrapper: it depends on the patched unwrapped package.
- `nix fmt` and `nix flake check --no-build`.

The window itself could not be launched in the build environment (no display). After deploying:

```sh
discord            # should reach the login or main window
journalctl --user -b | grep -i discord_desktop_core   # should be empty
```

## Removal

Delete the `let` block in `apps.nix` once `flake.lock` pins a nixpkgs that contains #596428. The locked nixpkgs has the fix when this prints a number above zero (it prints `0` on `c555305`):

```sh
grep -c localModulesRoot "$(nix eval --raw --impure --expr '(builtins.getFlake (toString ./.)).inputs.nixpkgs.outPath')/pkgs/by-name/di/discord/linux.nix"
```
