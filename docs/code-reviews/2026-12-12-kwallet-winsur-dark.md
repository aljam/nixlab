# KWallet auto-unlock and WinSur Dark text — 2026-12-12

## Context

Hyprland runs through SDDM/UWSM. Plasma 6 enables KWallet, but the SDDM PAM
service does not unlock the wallet, and Qt applications launched from Hyprland
need the KDE platform theme to read the Plasma color scheme.

## Changes

- Enable `security.pam.services.sddm.kwallet` with `kdePackages.kwallet-pam`.
- Force the KWallet auth rule to order `0` so it runs before SDDM's
  `include login`; otherwise `pam_unix` can succeed first and skip it.
- Set `QT_QPA_PLATFORMTHEME=kde` for Hyprland sessions.
- Keep the existing WinSur Dark look-and-feel and color scheme, and pin the
  normal foreground colors in `kdeglobals` to white.

## Security

PAM auto-unlock only works when the login password matches the `kdewallet`
password, the wallet is named `kdewallet`, and the wallet uses Blowfish
encryption. Passwordless SDDM autologin is not enabled because it removes the
# authentication token needed to unlock the wallet and weakens physical security.

## Validation

- `nix flake check`
- Rebuild `navi` or `oryx`, log in through SDDM, and check
  `journalctl -b --grep=pam_kwallet` for `pam_sm_authenticate` and
  `pam_sm_open_session`.
- Confirm `kwallet-query -l kdewallet` works without a prompt.
- Open a KDE/Qt application under Hyprland and confirm WinSur Dark colors and
  white text.

## Rollback

Revert this commit. The PAM rule and `kdeglobals` overrides are independent of
the Hyprland compositor configuration.
