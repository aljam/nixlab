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
          rev = "89d7be61a806d0ac7d0aeee976082bb3712dbb46";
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
