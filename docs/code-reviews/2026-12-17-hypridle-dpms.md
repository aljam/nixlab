# Hypridle DPMS does not trigger

## Evidence

- `systemctl --user status hypridle` reports `active (running)` on navi.
- `systemd-inhibit --list` shows only `sleep` inhibitors, not `idle` inhibitors.
- hypridle logs `found 2 rules`, confirming both listeners were loaded.

## Root cause

The 2100-second DPMS listener calls the Hyprland DPMS dispatcher with
`action = "off"` and `action = "on"`. The current Hyprland Lua dispatcher accepts
`disable` and `enable`, so the timer fires but the dispatcher does nothing.

## Fix

- Change the DPMS actions to `disable` and `enable`.
- Enable `misc.mouse_move_enables_dpms` and `misc.key_press_enables_dpms` so input
  wakes the displays after DPMS turns them off.

## Verification

- `nix flake check`
- Rebuild the home profile and confirm the generated `hypridle.conf` contains the
  corrected actions.
- Temporarily lower the DPMS timeout, wait for the displays to turn off, then move
  the mouse or press a key and confirm they turn back on.

## Risk

Low. The change is limited to the Hyprland desktop module and does not alter the
lock timeout or sleep handling.
