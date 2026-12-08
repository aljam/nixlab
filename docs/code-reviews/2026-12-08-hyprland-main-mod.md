# Hyprland Lua configuration corrections — 2026-12-08

## Context

The Lua migration in the prior Hyprland configuration change loads successfully, but Hyprland rejects four settings at runtime:

```text
unknown config key 'monitor'
error setting 'general.col.inactive_border': invalid color "rgba(94e2d5ee) 45deg"
error setting 'general.col.active_border': invalid color "rgba(89b4faee) rgba(94e2d5ee) 45deg"
unknown config key 'input.touchpad.sensitivity'
unknown config key 'gestures.workspace_swipe'
```

## Change

- Move monitor configuration out of `hl.config` and use `hl.monitor(",preferred,auto,1")`.
- Replace the invalid border gradients with single-color values.
- Remove unsupported `input.touchpad.sensitivity`.
- Remove unsupported `gestures.workspace_swipe`.

No keybindings, UWSM integration, or other settings are changed.

## Validation

```bash
nixos-rebuild build --flake .#navi
sudo nixos-rebuild switch --flake .#navi
hyprctl configerrors
Hyprland --verify-config
```

The expected result is no configuration errors from `main.lua`.
