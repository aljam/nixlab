# Hyprlock display timeout

Date: 2026-12-16
Status: proposed

## Problem

`hyprlock` has no built-in DPMS timeout. The session locks after 1800 seconds, but the displays stay on indefinitely while the lock screen is shown.

## Change

Add a second `hypridle` listener that fires 300 seconds after the lock timeout (2100 seconds total):

- `on-timeout = hyprctl dispatch dpms off`
- `on-resume = hyprctl dispatch dpms on`

The listener is intentionally unconditional. The earlier `condition_cmd = pidof hyprlock` version did not fire reliably, matching reports that the conditional listener can defer indefinitely. The lock listener still runs first at 1800 seconds.

## Scope

One listener in `users/aljam/modules/desktop/hyprland.nix`. No package, PAM, or Hyprland changes.

## Verification

- `nix flake check`
- Rebuild the home profile and confirm `~/.config/hypr/hypridle.conf` contains the new listener.
- Lock the session, wait past the timeout, and confirm the display turns off; press a key and confirm it turns back on.

## Rollback

Remove the second listener and rebuild. The existing 1800-second lock behavior is unchanged.
