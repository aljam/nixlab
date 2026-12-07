{ pkgs, ... }:

{
  home.packages = with pkgs; [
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
  ];

  home.packages = [
    inputs.jonabron.packages.x86_64-linux.urbit
  ];
}
