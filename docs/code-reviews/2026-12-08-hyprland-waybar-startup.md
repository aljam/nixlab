# Hyprland Waybar startup correction — 2026-12-08

## Context

Waybar was installed and enabled through Home Manager, but the Hyprland Lua configuration did not register a startup handler. Therefore, Waybar did not launch when a Hyprland session started.

## Change

Add the Lua equivalent of `exec-once waybar`:

```lua
hl.on("hyprland.start", function()
  hl.exec_cmd("waybar")
end)
```

This starts Waybar once when Hyprland starts. It does not restart Waybar on configuration reload, avoiding duplicate bars.

## Validation

```bash
nixos-rebuild build --flake .#navi
sudo nixos-rebuild switch --flake .#navi
hyprctl configerrors
pgrep -a waybar
```

After starting Hyprland, Waybar should be running and visible.
