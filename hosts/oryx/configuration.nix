{
  lib,
  ...
}:

{
  imports = [
    ./hardware-configuration.nix
    ./gaming.nix
    ../../modules/roles/desktop-node.nix
    ../../modules/hardware/system76-laptop.nix
    ../../modules/features/power-profiles.nix
    ../../users/aljam/modules/features/deploy-keychain.nix
  ];

  # Allow Nix builds, including NixOS VM integration tests, to use KVM.
  # This requires Intel VT-x to be enabled in the host firmware.
  nix.settings.extra-sandbox-paths = [ "/dev/kvm" ];

  modules.features.power-profiles.enable = true;
  services.power-profiles-daemon.enable = lib.mkForce true;

  # Fingerprint login. Only useful if the laptop has a reader that libfprint
  # supports: check `lsusb`, then `fprintd-list $USER` after a rebuild. Enrol
  # with `fprintd-enroll`. PAM treats a fingerprint as sufficient, so the
  # password still works everywhere.
  services.fprintd.enable = true;
}
