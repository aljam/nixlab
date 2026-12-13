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

  # Use the system `betterbird` wrapper so the menu entry also gets the
  # Wayland flag and the discovered profile path.
  xdg.desktopEntries."eu.betterbird.Betterbird" = {
    name = "Betterbird";
    genericName = "Mail Client";
    comment = "Fine-tuned version of Mozilla Thunderbird";
    exec = "betterbird %u";
    icon = "eu.betterbird.Betterbird";
    categories = [
      "Network"
      "Email"
      "Office"
    ];
    mimeTypes = [
      "message/rfc822"
      "x-scheme-handler/mailto"
      "application/x-xpinstall"
    ];
    terminal = false;
    settings.StartupWMClass = "Betterbird";
  };
}
