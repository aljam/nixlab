{
  lib,
  pkgs,
  inputs,
  ...
}:

{
  imports = [
    inputs.nixos-hardware.nixosModules.system76
    ./hardware-configuration.nix
    ./gaming.nix
    ../../modules/roles/desktop-node.nix
    ../../modules/hardware/system76-laptop.nix
    ../../modules/features/usbguard.nix
    ../../users/aljam/modules/features/deploy-keychain.nix
  ];

  # Allow Nix builds, including NixOS VM integration tests, to use KVM.
  # This requires Intel VT-x to be enabled in the host firmware.
  nix.settings.extra-sandbox-paths = [ "/dev/kvm" ];

  # Canonical System76 laptop power management: keep system76-power and leave
  # power-profiles-daemon off. desktop-node and a forced PPD enable previously
  # ran both managers together.
  services.power-profiles-daemon.enable = lib.mkForce false;

  programs.gamemode.settings.custom = {
    start = lib.mkForce "${pkgs.system76-power}/bin/system76-power profile performance";
    end = lib.mkForce "${pkgs.system76-power}/bin/system76-power profile balanced";
  };

  # Laptop joins untrusted networks; randomize the Wi-Fi MAC per scan and connect.
  networking.networkmanager.wifi.scanRandMacAddress = true;
  networking.networkmanager.wifi.macAddress = "random";

  # Replaces GRUB. System76 Open Firmware has its own Secure Boot menu: follow
  # the Oryx section of docs/runbooks/secure-boot.md before the first rebuild.
  modules.features.secureBoot.enable = true;

  # Campus laptop: block USB devices plugged in after boot. Usage and recovery:
  # docs/USBGUARD.md
  modules.features.usbguard.enable = true;

  # Declarative allowlist from `sudo usbguard generate-policy` on oryx.
  # Setting `rules` freezes the policy: `usbguard allow-device -p` no longer
  # persists; add rules here instead. Keyboard/trackpad are covered by
  # presentDevicePolicy = "allow" in the feature module.
  services.usbguard.rules = ''
    allow id 1d6b:0002 serial "0000:00:0d.0" name "xHCI Host Controller" hash "d3YN7OD60Ggqc9hClW0/al6tlFEshidDnQKzZRRk410=" parent-hash "Y1kBdG1uWQr5CjULQs7uh2F6pHgFb6VDHcWLk83v+tE=" with-interface 09:00:00 with-connect-type ""
    allow id 1d6b:0003 serial "0000:00:0d.0" name "xHCI Host Controller" hash "G+G3Mro8zBWJavFOAQUtoNiOsZSfBCt2XqHfOufYFis=" parent-hash "Y1kBdG1uWQr5CjULQs7uh2F6pHgFb6VDHcWLk83v+tE=" with-interface 09:00:00 with-connect-type ""
    allow id 1d6b:0002 serial "0000:00:14.0" name "xHCI Host Controller" hash "jEP/6WzviqdJ5VSeTUY8PatCNBKeaREvo2OqdplND/o=" parent-hash "rV9bfLq7c2eA4tYjVjwO4bxhm+y6GgZpl9J60L0fBkY=" with-interface 09:00:00 with-connect-type ""
    allow id 1d6b:0003 serial "0000:00:14.0" name "xHCI Host Controller" hash "E8Zs26CP5+JQoiPVmDSuTb4j11VatW+WHlWxiX8+qJc=" parent-hash "rV9bfLq7c2eA4tYjVjwO4bxhm+y6GgZpl9J60L0fBkY=" with-interface 09:00:00 with-connect-type ""
    allow id 05e3:0610 serial "" name "USB2.1 Hub" hash "eaDmKUFPRANSnN2yVtOrLQd7Mc4Ll2U+84uiqrKmbQ0=" parent-hash "jEP/6WzviqdJ5VSeTUY8PatCNBKeaREvo2OqdplND/o=" via-port "3-2" with-interface { 09:00:01 09:00:02 } with-connect-type "unknown"
    allow id 046d:c088 serial "AF86A20E53ACCBC1" name "G Pro Wireless Gaming Mouse" hash "wC8Wr9uhxjOwivrwISvrMcRr3ZyEl/XylOwbEwkmgsI=" parent-hash "jEP/6WzviqdJ5VSeTUY8PatCNBKeaREvo2OqdplND/o=" with-interface { 03:01:02 03:01:01 03:00:00 } with-connect-type "unknown"
    allow id 0bda:9210 serial "012345679257" name "HAGIBIS" hash "Wr7kHk7QLh9MeoCN07DuGRYWy+Vh3lf3niIudecxmSc=" parent-hash "jEP/6WzviqdJ5VSeTUY8PatCNBKeaREvo2OqdplND/o=" with-interface 08:06:50 with-connect-type "unknown"
    allow id 046d:c539 serial "" name "USB Receiver" hash "zPVf0/h8u0iaLZgla3hm9BjINDTSEEIMF/GWCyOYCwo=" parent-hash "jEP/6WzviqdJ5VSeTUY8PatCNBKeaREvo2OqdplND/o=" via-port "3-6" with-interface { 03:01:01 03:01:02 03:00:00 } with-connect-type "unknown"
    allow id 04f2:b7c3 serial "01.00.00" name "Chicony USB2.0 Camera" hash "X+2b+Mi5OhDxUH+5tBCEFwZ6La/MEFZKYmfOO3MUzUQ=" parent-hash "jEP/6WzviqdJ5VSeTUY8PatCNBKeaREvo2OqdplND/o=" with-interface { 0e:01:01 0e:02:01 0e:02:01 0e:02:01 0e:02:01 0e:02:01 0e:02:01 0e:02:01 0e:02:01 0e:02:01 0e:02:01 0e:02:01 0e:02:01 0e:01:01 0e:02:01 0e:02:01 fe:01:01 } with-connect-type "unknown"
    allow id 8087:0033 serial "" name "" hash "ciwwGozaSw4maEXfs4NdvETeMt6bnFEK6f4vmCqfud0=" parent-hash "jEP/6WzviqdJ5VSeTUY8PatCNBKeaREvo2OqdplND/o=" via-port "3-10" with-interface { e0:01:01 e0:01:01 e0:01:01 e0:01:01 e0:01:01 e0:01:01 e0:01:01 e0:01:01 } with-connect-type "unknown"
  '';
}
