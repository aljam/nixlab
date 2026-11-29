{
  pkgs,
  ...
}:

{
  home.packages = with pkgs; [
    oh-my-fish
  ];

  programs.fish.enable = true;
}
