# Hyprland Lua configuration review — 2026-12-08

## Root cause

Hyprland 0.55 and later use Lua configuration (`hyprland.lua`) rather than hyprlang. Home Manager generated Lua from the module's hyprlang-style `settings`, including an invalid `$mainMod` variable. Lua rejected it with:

```text
/home/aljam/.config/hypr/hyprland.lua:5: <name> expected near '$'
```

## Change

- Set `wayland.windowManager.hyprland.configType = "lua"`.
- Clear `settings` so Home Manager no longer emits hyprlang-style statements into Lua.
- Add an autoloaded `main.lua` through `extraLuaFiles`.
- Use valid Lua variables and `hl.bind` / `hl.dsp.*` APIs.

## Intentional scope reduction

This change restores a working Hyprland session and the core keybindings. It temporarily omits:

- Custom animation bezier curves and animation entries.
- `windowrulev2` floating rules.

These should be migrated only after the session is stable, using Hyprland's Lua APIs.

## Validation

```bash
nixos-rebuild build --flake .#navi
sudo nixos-rebuild switch --flake .#navi
hyprctl configerrors
Hyprland --verify-config
```

Then confirm:

- Hyprland starts.
- `SUPER + Return` opens Kitty.
- `SUPER + D` opens Rofi.
- Workspace and window-management binds work.
