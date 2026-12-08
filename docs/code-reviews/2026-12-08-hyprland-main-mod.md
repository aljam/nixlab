# Hyprland `$mainMod` review — 2026-12-08

## Finding

`users/aljam/modules/desktop/hyprland.nix` used `$mainMod` in every `bind` and `bindm` entry, but never defined the variable. Hyprland therefore could not resolve the keybindings.

This was already recorded as an open correctness finding in `docs/code-reviews/2026-12-04-desktop-hardware-additions.md`.

## Change

Define the variable once in the Home Manager Hyprland settings:

```nix
"$mainMod" = "SUPER";
```

This is intentionally the smallest change. It does not alter UWSM startup, monitor configuration, keybindings, or the configuration format.

## Out of scope

Do not migrate Home Manager-generated Hyprland configuration to Lua in this change. First validate that the missing variable was the actual runtime failure; a format migration would be a separate, larger change.

## Validation

```bash
nixos-rebuild build --flake .#navi
Hyprland --verify-config
hyprctl configerrors
```

If Hyprland is not running:

```bash
journalctl --user -b | grep -iE 'hyprland|uwsm|wayland|error' | tail -100
```
