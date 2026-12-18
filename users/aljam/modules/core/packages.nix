{ inputs, pkgs, ... }:

let
  # Fuzzy search across nixpkgs packages, NixOS and Home Manager options via fzf.
  # Wraps nix-search-tv's bundled nixpkgs.sh integration (fzf comes from shell.nix).
  ns = pkgs.writeShellScriptBin "ns" (builtins.readFile "${pkgs.nix-search-tv.src}/nixpkgs.sh");
in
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
      nix-search-tv
      ns
    ]
    ++ [
      inputs.jonabron.packages.x86_64-linux.urbit
    ];
}
