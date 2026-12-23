{
  config,
  lib,
  ...
}:

let
  cfg = config.modules.features.usbguard;
in
{
  options.modules.features.usbguard.enable =
    lib.mkEnableOption "USBGuard, blocking unknown USB devices plugged in after boot";

  config = lib.mkIf cfg.enable {
    services.usbguard = {
      enable = true;

      # Devices already attached when the daemon starts stay authorised, so
      # internal hubs, the webcam, Bluetooth, and the built-in keyboard and
      # trackpad keep working even with an empty rule set.
      presentDevicePolicy = "allow";

      # Anything plugged in later is blocked until it is allowed with the CLI.
      implicitPolicyTarget = "block";

      IPCAllowedUsers = [
        "root"
        "aljam"
      ];

      # Leave `rules` unset so the daemon uses the mutable rule file under
      # /var/lib/usbguard. Setting `rules` here would freeze the policy and
      # make `usbguard allow-device -p` unable to persist a rule.
      #
      # After generating a baseline on the laptop:
      #   sudo usbguard generate-policy
      # paste the output into `rules` if you want a declarative policy.
      # Useful class rules, once you have confirmed the hardware:
      #   allow with-interface one-of { 09:00:* }  # USB hubs
      #   allow id 1050:*                         # YubiKey
    };
  };
}
