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
      (old: {
        src = inputs.hyprland-virtual-desktops;

        nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.perl ];

        postPatch = ''
          perl -0pi -e 's/if \(monitor\)\s*printLog\(std::format\([^;]+;//s' src/VirtualDeskManager.cpp
        '';
      });
in
{
  wayland.windowManager.hyprland.plugins = lib.mkForce [ virtual-desktops ];
}
