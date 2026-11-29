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
    hash = "sha256-Uacbt86KsExXN6exsynCUrzY5AYkBk5SUDUWYPYEkL8=";
  };
in
{
  home.packages = with pkgs; [
    oh-my-fish
  ];

  programs.starship = {
    enable = true;

    settings = {
      add_newline = true;

      format = ''
        $directory$git_branch$git_status$cmd_duration$line_break$character
      '';

      directory = {
        truncation_length = 3;
        truncate_to_repo = true;
        style = "bold cyan";
      };

      git_branch = {
        style = "bold purple";
      };

      git_status = {
        style = "bold yellow";
      };

      character = {
        success_symbol = "[❯](bold green)";
        error_symbol = "[❯](bold red)";
      };
    };
  };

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
      starship init fish | source
    '';
  };
}
