{ pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix
    ../../modules/roles/desktop-node.nix
    ../../modules/hardware/navi-desktop.nix
    ../../modules/features/huggingface-cli.nix
  ];

  programs.corectrl.enable = true; # AMD Overclocking/Undervolting

  # Runtime dependency of the DMS amdGpuMonitorRevive plugin.
  environment.systemPackages = [ pkgs.amdgpu_top ];

  # Keep the TV's HDMI output registered when the TV is powered off.
  # Without this, HDMI hotplug removal can move workspaces and windows.
  boot.kernelParams = [ "video=HDMI-A-1:e" ];

  modules.features.huggingfaceCli.enable = true;
}
