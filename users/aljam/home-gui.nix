{
  config,
  pkgs,
  ...
}:

{
  imports = [
    ./modules/core/opencode.nix
    ./modules/core/qwen.nix
    ./modules/desktop/apps.nix
    ./modules/desktop/hyprland.nix
    ./modules/desktop/kitty.nix
    ./modules/desktop/obs.nix
    ./modules/desktop/plasma-translucency.nix
    ./modules/desktop/plasma.nix
    ./modules/desktop/rice-polish.nix
    ./modules/desktop/winsur-dark.nix
  ];

  home.packages = with pkgs; [
    # --- ArtCraft creative suite ---
    photocraft
    vectorcraft
    filmcraft
    lightcraft
    pdfcraft
    effectcraft
    designcraft
    cadcraft
    deckcraft
    gridcraft
    soundcraft
    wordcraft
  ];

  xdg.enable = true;
}
