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

  # Replaces GRUB. System76 Open Firmware has its own Secure Boot menu: follow
  # the Oryx section of docs/runbooks/secure-boot.md before the first rebuild.
  modules.features.secureBoot.enable = true;
}
