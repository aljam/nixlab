{
  config,
  pkgs,
  stablePackages,
  inputs,
  ...
}:
{
  home.packages = with pkgs; [
    deadbeef-with-plugins
    discord
    betterdiscordctl
    telegram-desktop
    # Element otherwise probes the legacy KWallet backend under Hyprland and
    # prompts even though pam_kwallet5 unlocked the KWallet 6 daemon.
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
