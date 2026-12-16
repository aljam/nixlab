# Rofi search entry text color

Date: 2026-12-16

## Scope

- `users/aljam/modules/desktop/hyprland.nix`: set `text-color: #ffffff` on the rofi `entry` widget so typed search text is white.

## Review

- KISS: one property in the existing inline `config.rasi`; no new theme file or module.
- DRY: the config already lives in the desktop module used by both desktops.
- Security: cosmetic only; no secrets, services, ports, or permissions changed.
- Behavior: the placeholder stays `#6c7086`; result and selected-row colors are unchanged.

## Verification

- `nix flake check --no-build`
- Rebuild the Home Manager profile and open rofi with `rofi -show drun`; type a query and confirm the text is white.

## Rollback

- Remove the `text-color` line from the `entry` block.
