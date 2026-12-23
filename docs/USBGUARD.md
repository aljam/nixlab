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

Permanent, by appending a rule to the live policy:

```bash
usbguard allow-device -p <id>
usbguard block-device -p <id>
```

`-p` works because `services.usbguard.rules` is unset, so the daemon uses the
mutable rule file under `/var/lib/usbguard`. A Nix-managed `rules` string
would freeze the policy.

## Generate a baseline policy

With the devices you trust already attached:

```bash
sudo usbguard generate-policy
```

Review the output. To keep the policy in NixOS, paste it into
`services.usbguard.rules` on `oryx` (or into the usbguard feature module) and
rebuild. After that, `allow-device -p` can no longer persist rules; change
the Nix expression instead.

Class rules you may add after you confirm the hardware:

```
allow with-interface one-of { 09:00:* }
allow id 1050:*
```

The first allows USB hubs. The second allows YubiKey devices (`1050` is the
Yubico vendor id). Do not paste a generated policy into the repository until
you have checked that it matches this laptop.

## Recover if a needed device is blocked

Reboot with the keyboard and mouse attached. `presentDevicePolicy = "allow"`
authorises whatever is present when the daemon starts, so those devices work
again even if the rule set is empty.

If the internal keyboard still works, list devices and allow the blocked one
instead of rebooting.

An external USB keyboard that is unplugged and plugged back in after boot is
treated as a new device and is blocked until you allow it or reboot with it
attached.
