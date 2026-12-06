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
}
