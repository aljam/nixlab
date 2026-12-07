{ inputs, pkgs, ... }:

{
  home.packages =
    with pkgs;
    [
      jq
      lazygit
      gh
      sops
      gcc
      gnumake
      unzip
      xclip
      gnupg
      libxcrypt-legacy
    ]
    ++ [
      inputs.jonabron.packages.x86_64-linux.urbit
    ];
}
