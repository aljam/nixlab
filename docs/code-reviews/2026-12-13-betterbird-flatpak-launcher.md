# Betterbird Flatpak launcher

Date: 2026-12-13

## Problem

Betterbird is installed through `services.flatpak.packages` as
`eu.betterbird.Betterbird`. Flatpak exports the application command under the
application ID, so a bare `betterbird` command is not guaranteed to exist.
The Hyprland session startup runs `betterbird` after a short delay, which means
the mail client can fail to start without an obvious error.

The desktop menu entry still works because Flatpak installs a `.desktop` file
that invokes `flatpak run eu.betterbird.Betterbird`.

## Findings

- The NUR package is pinned to `140.7.1esr-bb18`, an end-of-life 140 ESR build.
  It is not a good fallback for a current desktop.
- Flathub currently provides the 153 ESR series, which is the supported branch.
- The missing piece is only the command name expected by the Hyprland autostart.

## Change

Add a small wrapper in the shared Flatpak feature module:

```nix
environment.systemPackages = [
  (pkgs.writeShellScriptBin "betterbird" ''
    exec ${pkgs.flatpak}/bin/flatpak run eu.betterbird.Betterbird "$@"
  '')
];
```

This keeps the Flatpak as the packaging source and makes `betterbird` work on
every desktop host that imports `desktop-node.nix`, without adding a
Hyprland-only launch path.

## Security and scope

- No new Flatpak permissions or overrides are added.
- The wrapper runs as the logged-in user and only forwards arguments to the
  existing Flatpak application.
- The change is limited to the desktop Flatpak module; server hosts are not
  affected.

## Validation

1. Rebuild a desktop host.
2. Confirm `command -v betterbird` resolves to the wrapper.
3. Run `betterbird --version` and confirm a 153 ESR version.
4. Restart Hyprland and confirm Betterbird starts once.
5. Confirm `flatpak list --app | grep -i betterbird` still shows the app.

## Risks

If the Flathub application ID changes, the wrapper must be updated with it.
That is preferable to hard-coding a versioned binary path and keeps updates in
Flatpak's normal update flow.
