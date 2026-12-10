# Remove the crashing virtual-desktops plugin

## Symptom

Hyprland exits with `SIGSEGV` when the TV on `HDMI-A-1` powers off or on.

## Root cause

The crash report shows the fault inside `virtual-desktops` 2.2.8:

```
VirtualDeskManager::deleteInvalidMonitorsOnAllVdesks(...)
onMonitorRemoved(...)
CMonitor::onDisconnect(...)
SDRMConnector::disconnect()
```

Aquamarine reports the HDMI connector disconnecting, and the plugin dereferences stale monitor state while rebuilding vdesk layouts. The old store path remains selected even after the flake input is updated, so the minimal reliable fix is to stop loading the plugin.

## Change

- Remove the `virtual-desktops` plugin from the Hyprland module.
- Remove its configuration block and plugin-specific keybindings.
- Remove the plugin-backed Waybar module and package.
- Bind `SUPER+1..9` to native Hyprland workspaces and `SUPER+SHIFT+1..9` to move windows there.

## Trade-off

Native workspaces are per-output rather than shared across monitors. The crash path is removed entirely.

## Validation

```bash
nixos-rebuild build --flake .#navi
sudo nixos-rebuild switch --flake .#navi
```

Log out and back in, then power the TV off and on. Hyprland must remain running and `HDMI-A-1` must return.

## Rollback

Revert this commit. The previous plugin configuration and keybindings return unchanged.
