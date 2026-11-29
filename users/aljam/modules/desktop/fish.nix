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
    hash = "sha256-+u8ZHiqUlNrmzOcUijnK575FhPFGulIfcA6ZmyTxFhg=";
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
