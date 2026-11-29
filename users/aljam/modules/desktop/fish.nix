{
  lib,
  pkgs,
  ...
}:

let
  tokyonight-fish = pkgs.fetchFromGitHub {
    owner = "axkirillov";
    repo = "tokyonight-fish";
    rev = "master";
    hash = lib.fakeSha256;
  };
in
{
  home.packages = with pkgs; [
    oh-my-fish
  ];

  programs.fish = {
    enable = true;

    plugins = [
      {
        name = "tokyonight-fish";
        src = tokyonight-fish;
      }
    ];

    interactiveShellInit = ''
      theme_tokyonight storm
    '';
  };
}
