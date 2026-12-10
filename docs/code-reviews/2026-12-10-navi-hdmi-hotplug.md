# Hyprland TV power-cycle stability

## Symptom

On `navi`, Hyprland breaks when the TV is powered on or off. The TV is `HDMI-A-1` at `0x0`; the ultrawide is `DP-2` at `4096x0`.

## Root cause

Powering off the TV drops the HDMI hotplug signal, so Hyprland removes `HDMI-A-1` from the output layout. Windows and workspaces are migrated to `DP-2`. When the TV returns, the output is re-added and the prior layout is not restored reliably.

## Change

Add one kernel parameter on `navi`:

```nix
boot.kernelParams = [ "video=HDMI-A-1:e" ];
```

This keeps the HDMI connector enabled even when the TV stops asserting hotplug, preventing Hyprland from tearing down and rebuilding the monitor layout.

## Scope

One host, one line. No Hyprland config, plugin, Waybar, or workspace changes.

## Validation

```bash
sudo nixos-rebuild switch --flake .#navi
hyprctl monitors all
```

Power the TV off and on, then confirm `HDMI-A-1` remains present in `hyprctl monitors all` and windows stay on their original outputs.

## Rollback

Remove the `boot.kernelParams` line and rebuild. This returns to the previous hotplug behaviour.

## Follow-up

If the TV still causes workspace reassignment, pin workspaces to outputs with explicit `hl.workspace_rule` monitor assignments as a separate change.
