{
  config,
  lib,
  pkgs,
  stablePackages,
  inputs,
  ...
}:
{
  # Betterbird looks in ~/.thunderbird, but the existing profile lives under
  # ~/.config/thunderbird. Keep one profile by linking the expected path.
  home.activation.prepareBetterbirdProfile = lib.hm.dag.entryBefore [ "linkGeneration" ] ''
    if [ -e "$HOME/.thunderbird" ] && [ ! -L "$HOME/.thunderbird" ]; then
      mv "$HOME/.thunderbird" "$HOME/.thunderbird.pre-nix-$(date +%s)"
    fi
  '';

  home.file.".thunderbird".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.config/thunderbird";

  home.packages = with pkgs; [
    nur.repos.foolnotion.betterbird
    deadbeef-with-plugins
    discord
    betterdiscordctl
    telegram-desktop
    # Plasma 6 unlocks KWallet6 via ksecretd. Element must use the same backend.
    (element-desktop.override { commandLineArgs = "--password-store=kwallet6"; })
    mpv
    obsidian
    librewolf
    gimp
    krita
    blender
    qbittorrent
    inkscape
    super-slicer
    davinci-resolve
    libreoffice-qt
    hunspell
    hunspellDicts.en_US
    hyphenDicts.en_US
    stablePackages.lutris
    heroic
    protonup-qt
    mangohud
    corectrl
    vscodium
    intellij-idea
    unnamed-sdvx-clone
    qjackctl
    # Replaces 'stable' - has the multilib + staging patches for Sound Voltex (EAC)
    wineWow64Packages.stagingFull
    winetricks
    yazi
    imv
    pavucontrol
    pamixer
    cliphist
    libnotify
    reaper
    lmms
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
}
