{ pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix
    ../../modules/roles/desktop-node.nix
    ../../modules/features/huggingface-cli.nix
  ];

  boot.loader.grub.gfxmodeEfi = "3440x1440";
  boot.loader.grub.gfxmodeBios = "3440x1440";
  boot.loader.grub.gfxpayloadEfi = "keep";

  boot.extraModprobeConfig = "options usb-storage use_uas=0";
  boot.kernelParams = [
    "usb-storage.quirks=152d:0551:u"
    "usbcore.autosuspend=-1"
    "video=DP-2:3440x1440@165"
    # Keep the TV's HDMI output registered when the TV is powered off.
    # Without this, HDMI hotplug removal can move workspaces and windows.
    "video=HDMI-A-1:e"
  ];

  programs.corectrl.enable = true; # AMD Overclocking/Undervolting

  # Runtime dependency of the DMS amdGpuMonitorRevive plugin.
  environment.systemPackages = [ pkgs.amdgpu_top ];

  modules.features.huggingfaceCli.enable = true;
}
