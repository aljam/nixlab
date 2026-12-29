# USBGuard on oryx

`oryx` runs USBGuard so a USB device plugged in after boot stays blocked until
you allow it. Devices that were already attached when the daemon started,
including internal hubs, the webcam, Bluetooth, and the built-in keyboard and
trackpad, stay authorised. The module is `modules/features/usbguard.nix`.
`aljam` can talk to the daemon without `sudo`.

`navi` does not enable this module.

## List devices

```bash
usbguard list-devices
```

Each line starts with a numeric id and a target: `allow`, `block`, or
`reject`. Use that id in the commands below.

## Allow or block a plugged-in device

Temporary, until the device is unplugged or the daemon restarts:

```bash
usbguard allow-device <id>
usbguard block-device <id>
```

These changes do not last, because the allowlist is set in Nix.

## Allow a device permanently

Rules live in `services.usbguard.rules` in `hosts/oryx/configuration.nix`. That
freezes the policy, so `usbguard allow-device -p` cannot save a rule.

1. Plug in the device and allow it for now with the command above.
2. Run `sudo usbguard generate-policy` and find the line for the device.
3. Check that it is the right device, add the line to `rules`, and rebuild.

Class rules you may add after you confirm the hardware:

```
allow with-interface one-of { 09:00:* }
allow id 1050:*
```

The first allows USB hubs. The second allows YubiKey devices (`1050` is the
Yubico vendor id).

## Recover if a needed device is blocked

Reboot with the keyboard and mouse attached. `presentDevicePolicy = "allow"`
authorises whatever is present when the daemon starts, so those devices work
again even if the rule set is empty.

If the internal keyboard still works, list devices and allow the blocked one
instead of rebooting.

An external USB keyboard that is unplugged and plugged back in after boot is
treated as a new device and is blocked until you allow it or reboot with it
attached.
