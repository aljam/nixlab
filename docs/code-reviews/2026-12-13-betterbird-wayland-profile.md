# Betterbird Wayland and profile launch

Date: 2026-12-13

## Problem

Betterbird runs from Flathub. Inside the Flatpak sandbox, `DISPLAY` is empty
and `WAYLAND_DISPLAY` is available, but the installed permissions did not
include the Wayland socket. Betterbird therefore tried X11 and failed with
`no DISPLAY environment variable specified`.

The existing mail profile is outside the Flatpak sandbox at
`~/.config/thunderbird/d4bl3fd5.default`. Without an explicit profile path,
Flatpak uses its private `~/.var/app/eu.betterbird.Betterbird/.thunderbird`
directory and appears to lose the account setup.

## Change

- Add the Wayland socket to the Betterbird Flatpak override.
- Keep the existing cups, pcsc, and pulseaudio sockets.
- Set `MOZ_ENABLE_WAYLAND=1` in the Flatpak environment.
- Grant the Flatpak read-write access to the existing profile directory.
- Extend the `betterbird` wrapper to pass `-profile` when that profile exists.

## Why this shape

The wrapper keeps the existing `betterbird` command used by the Hyprland
autostart. The Flatpak override makes the same permissions apply when the app
is launched from the desktop menu. The profile fallback means the wrapper still
starts if the profile is moved or removed.

## Security and scope

- The override adds only the Wayland socket and read-write access to the
  Thunderbird profile directory.
- No secrets are stored in the Nix store.
- The change is limited to desktop hosts that import `desktop-node.nix`.

## Validation

1. Rebuild a desktop host.
2. Run `betterbird` from a Hyprland terminal.
3. Confirm the existing accounts and mail are present.
4. Confirm `flatpak info --show-permissions eu.betterbird.Betterbird` includes
   `wayland` and the profile path.
5. Launch Betterbird from the desktop menu and confirm it uses the same profile.

## Risks

The profile path includes the current profile ID. If the profile is renamed,
the wrapper falls back to the Flatpak default profile. Update the path in that
case.
