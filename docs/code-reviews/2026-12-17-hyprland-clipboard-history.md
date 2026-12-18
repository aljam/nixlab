# Hyprland-only clipboard history with tray icon

Date: 2026-12-17

## Scope

- `users/aljam/modules/desktop/hyprland.nix`:
  - Enable `services.copyq` (CopyQ clipboard manager, shows in the existing Waybar `tray` module).
  - Bind `SUPER + SHIFT + V` to `copyq toggle` to open clipboard history.
  - Add a `copyq.service` drop-in with `ExecCondition` so CopyQ only starts in a Hyprland session.

## Why CopyQ instead of cliphist-gui

`cliphist-gui` (midoBB/cliphist-gui) is not in nixpkgs and ships no flake, so it would
require a custom Go derivation with a pinned `vendorHash`. That hash cannot be
verified without a build, and an incorrect value breaks evaluation. CopyQ is
packaged, has a native tray icon, and monitors the clipboard natively on wlroots
compositors (Hyprland) without XWayland. This is the smallest change that works.

## Review

- KISS: one Home Manager service, one keybind, one systemd drop-in. No new flake inputs.
- DRY: reuses the exact `ExecCondition` pattern already used for `mako` in this module.
- Security: no secrets, ports, services, or permissions changed. CopyQ runs as the user.
- Scoping: `$XDG_CURRENT_DESKTOP = Hyprland` guard means Plasma sessions keep using
  their built-in Klipper and never start CopyQ.
- Conflict check: `SUPER + V` is already `window.float`, so the clipboard bind uses
  `SUPER + SHIFT + V`.

## Verification

- `nix flake check --no-build`
- Rebuild the Home Manager profile, log into a Hyprland session, confirm the CopyQ
  icon appears in Waybar's tray and that `SUPER + SHIFT + V` opens history.
- Log into Plasma and confirm `systemctl --user status copyq` is inactive (condition skipped).

## Rollback

- Remove the `services.copyq.enable` line, the `SUPER + SHIFT + V` bind, and the
  `copyq.service.d` drop-in.
