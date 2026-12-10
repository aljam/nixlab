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
        src = builtins.fetchGit {
          url = "https://github.com/levnikmyskin/hyprland-virtual-desktops";
          rev = "94662d89cf4f1a0965038c2350f1561f8f733bb0";
        };

        nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.perl ];

        postPatch = ''
          perl -0pi -e 's/if \(monitor\)\s*printLog\(std::format\([^;]+;//s' src/VirtualDeskManager.cpp
        '';
      });
in
{
  wayland.windowManager.hyprland.plugins = lib.mkForce [ virtual-desktops ];
}
