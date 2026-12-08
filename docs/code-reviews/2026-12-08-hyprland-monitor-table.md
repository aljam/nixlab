# Hyprland `hl.monitor` table correction — 2026-12-08

## Context

The Lua Hyprland configuration loads, but `hl.monitor` rejects the former hyprlang-style monitor string:

```lua
hl.monitor(",preferred,auto,1")
```

Hyprland reports:

```text
hl.monitor: argument must be a table
```

## Change

Use the documented fallback monitor rule:

```lua
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })
```

This applies preferred mode, automatic positioning, and scale 1 to monitors without a more specific rule.

## Validation

```bash
nixos-rebuild build --flake .#navi
sudo nixos-rebuild switch --flake .#navi
hyprctl configerrors
Hyprland --verify-config
```

The expected result is no configuration errors from `main.lua`.
