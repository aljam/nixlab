{
  inputs,
  lib,
  pkgs,
  ...
}:

let
  system = pkgs.stdenv.hostPlatform.system;

  virtual-desktops =
    inputs.hyprland-virtual-desktops.packages.${system}.virtual-desktops.overrideAttrs
      (_: {
        src = inputs.hyprland-virtual-desktops;
      });
in
{
  wayland.windowManager.hyprland.plugins = lib.mkForce [ virtual-desktops ];
}
