# CUPS printing and scanning on navi and oryx

## Goal

Add printing and scanning support for the Canon PIXMA MX532 and network printing for the HP Color LaserJet 2605dn on the desktops, without opening CUPS to the network.

## Change

Add `modules/features/printing.nix`, import it from `modules/roles/desktop-node.nix`, and enable it there so both `navi` and `oryx` receive it.

The module enables:

- CUPS with Gutenprint for the PIXMA MX532 (`bjc-PIXMA-MX532`).
- HPLIP for the HP Color LaserJet 2605dn PostScript PPD.
- `cups-bjnp`, the CUPS backend for Canon's BJNP network protocol.
- SANE with `sane-pixma` for USB and Wi-Fi scanning, plus `sane-airscan` as a fallback.
- `simple-scan` as the desktop scanning frontend.

CUPS keeps its default localhost-only listener. No firewall ports are opened.

## Scope

One new module, one import and one enable line in the desktop role, plus this review. Host-specific configuration is unchanged.

## Setup after rebuild

Rebuild either desktop:

```bash
sudo nixos-rebuild switch --flake .#navi
# or
sudo nixos-rebuild switch --flake .#oryx
```

### Canon PIXMA MX532

1. Find the printer address from the router or the printer's control panel.
2. Open `http://localhost:631/admin` and add the printer with:
   - Connection: `bjnp://<printer-ip>`
   - Make: Canon
   - Model: PIXMA MX532 (Gutenprint)
3. Print a test page.
4. Run `scanimage -L`; it should list a `pixma:...` device. Then scan with `simple-scan`.

If `scanimage -L` finds nothing, confirm the printer is on the same VLAN and that client isolation is off.

### HP Color LaserJet 2605dn

The 2605dn has a built-in JetDirect print server and supports direct TCP printing on port 9100. Give it a DHCP reservation or static address first.

```bash
lpadmin -p HP-Color-LaserJet-2605dn \
  -E \
  -v socket://<printer-ip>:9100 \
  -m HP/hp-color_laserjet_2605dn-ps.ppd.gz \
  -o printer-is-shared=false

lpadmin -d HP-Color-LaserJet-2605dn
lpstat -p -d
```

If CUPS rejects the PPD name, add the queue through `http://localhost:631/admin` and select the HP Color LaserJet 2605dn PostScript PPD.

## Validation

```bash
lpstat -p -d
scanimage -L
```

## Rollback

Remove the `printing.nix` import and `modules.features.printing.enable` line from `modules/roles/desktop-node.nix`, then rebuild. The module can stay in the tree unused.

## Notes

Gutenprint marks the MX532 driver as experimental. If print quality or duplex control is unacceptable, test Canon's `cnijfilter2` PPD as a separate change rather than adding the unfree driver by default.
