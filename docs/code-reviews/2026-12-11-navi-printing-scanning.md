# CUPS printing and scanning on navi

## Goal

Add printing and scanning support for the Canon PIXMA MX532 on `navi` without opening CUPS to the network.

## Change

Add `modules/features/printing.nix` and enable it only on `navi`.

The module enables:

- CUPS with the Gutenprint PPD for the PIXMA MX532 (`bjc-PIXMA-MX532`).
- `cups-bjnp`, the CUPS backend for Canon's BJNP network protocol.
- SANE with `sane-pixma` for USB and Wi-Fi scanning, plus `sane-airscan` as a fallback.
- `simple-scan` as the desktop scanning frontend.

CUPS keeps its default localhost-only listener. No firewall ports are opened.

## Scope

One new module, one import and one enable line on `navi`, plus this review. Other desktops are unchanged.

## Setup after rebuild

1. Rebuild `navi`.
2. Find the printer address from the router or the printer's control panel.
3. Open `http://localhost:631/admin` and add the printer with:
   - Connection: `bjnp://<printer-ip>`
   - Make: Canon
   - Model: PIXMA MX532 (Gutenprint)
4. Print a test page.
5. Run `scanimage -L`; it should list a `pixma:...` device. Then scan with `simple-scan`.

If `scanimage -L` finds nothing, confirm the printer is on the same VLAN and that client isolation is off.

## Validation

```bash
nixos-rebuild switch --flake .#navi
lpstat -p -d
scanimage -L
```

## Rollback

Remove the `printing.nix` import and `modules.features.printing.enable` line from `hosts/navi/configuration.nix`, then rebuild. The module can stay in the tree unused.

## Notes

Gutenprint marks the MX532 driver as experimental. If print quality or duplex control is unacceptable, test Canon's `cnijfilter2` PPD as a separate change rather than adding the unfree driver by default.
