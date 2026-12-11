# HP LaserJet MFP M234dw printing and scanning

## Goal

Replace the Canon PIXMA MX532 and HP Color LaserJet 2605dn setup with the HP LaserJet MFP M234dw on `navi` and `oryx`. CUPS remains localhost-only.

## Change

- Remove Gutenprint (Canon PPD) and `cups-bjnp` (Canon BJNP backend) from `modules/features/printing.nix`.
- Keep HPLIP for HP printing.
- Keep SANE with `sane-airscan` for wireless eSCL/AirScan scanning.
- Disable the default `pixma` backend so the old Canon scanner is not discovered.
- Enable Avahi for mDNS discovery of the printer and scanner. No firewall ports are opened.

The module is already imported and enabled by `modules/roles/desktop-node.nix`, so no host change is needed.

## Setup after rebuild

```bash
sudo nixos-rebuild switch --flake .#navi
# or
sudo nixos-rebuild switch --flake .#oryx
```

Remove the old queues if they still exist:

```bash
lpstat -p -d
lpadmin -x Canon-MX532
lpadmin -x HP-Color-LaserJet-2605dn
```

Add the M234dw with driverless IPP:

```bash
lpinfo -v
lpadmin -p HP-M234dw -E \
  -v "ipp://<printer-ip>/ipp/print" \
  -m everywhere \
  -o printer-is-shared=false
lpadmin -d HP-M234dw
```

If `everywhere` is rejected, list HPLIP models and add the queue through `http://localhost:631/admin`:

```bash
lpinfo -m | grep -i m234
```

## Wireless scanning

1. In the printer's embedded web server, enable eSCL/AirScan (HP may label it "eSCL" or "AirPrint scanning").
2. Run `scanimage -L`. The M234dw should appear as an `airscan:...` device.
3. Scan with `simple-scan`.

## Validation

```bash
lpstat -p -d
scanimage -L
```

Print a test page and scan one page from the flatbed and ADF.

## Rollback

Revert this commit, or restore the previous `printing.nix`. Existing CUPS queues are not removed by a rebuild; delete them with `lpadmin -x <queue>`.

## Notes

CUPS keeps its default localhost listener. No firewall ports are opened. Disabling `pixma` affects only Canon scanners; HP scanning uses `sane-airscan`.
