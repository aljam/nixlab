{
  lib,
  ...
}:

{
  imports = [
    ./hardware-configuration.nix
    ./gaming.nix
    ../../modules/roles/desktop-node.nix
    ../../modules/hardware/navi-desktop.nix
    ../../modules/features/power-profiles.nix
    ../../modules/features/huggingface-cli.nix
    ../../modules/features/printing.nix
    ../../users/aljam/modules/features/deploy-keychain.nix
  ];

  programs.corectrl.enable = true; # AMD Overclocking/Undervolting

  # Keep the TV's HDMI output registered when the TV is powered off.
  # Without this, HDMI hotplug removal can move workspaces and windows.
  boot.kernelParams = [ "video=HDMI-A-1:e" ];

  # Allow Nix builds, including NixOS VM integration tests, to use KVM.
  # This requires SVM/AMD-V to be enabled in the host firmware.
  nix.settings.extra-sandbox-paths = [ "/dev/kvm" ];

  modules.features.power-profiles.enable = true;
  modules.features.huggingfaceCli.enable = true;
  modules.features.printing.enable = true;
  services.power-profiles-daemon.enable = true;

  # Replaces GRUB. Follow docs/runbooks/secure-boot.md before the first rebuild:
  # the keys must exist, and the firmware step comes after.
  modules.features.secureBoot.enable = true;
}
