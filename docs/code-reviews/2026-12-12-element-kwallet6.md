# Element KWallet 6 backend — 2026-12-12

## Problem

Element prompts for the `kdewallet` password even though PAM unlocks the wallet
at SDDM login. Under Hyprland, Electron does not detect a KDE 6 session, so
Element can select the legacy KWallet backend instead of `kwallet6`.

## Change

Override `element-desktop` with `commandLineArgs = "--password-store=kwallet6"`.
The package's wrapper and desktop entry then launch Element with the KWallet 6
backend, matching the daemon unlocked by `pam_kwallet5`.

## Validation

- `nix flake check`
- Rebuild `navi`
- Launch Element and confirm it does not prompt for the wallet password
- `journalctl -b --grep=kwallet` should show `org.kde.kwalletd6`

## Rollback

Revert this commit to restore the default Element password-store detection.
