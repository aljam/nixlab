{
  config,
  pkgs,
  stablePackages,
  ...
}:

{
  home.packages = with pkgs; [
    thunderbird
    birdtray

    deadbeef-with-plugins
    discord
    betterdiscordctl
    telegram-desktop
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
    element-desktop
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
    jetbrains.idea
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
  ];

  # Start Birdtray with the desktop session so Thunderbird can remain
  # available from the system tray after its window is closed.
  xdg.configFile."autostart/birdtray.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=Birdtray
    Comment=Thunderbird system tray integration
    Exec=birdtray
    Icon=birdtray
    Terminal=false
    Categories=Network;Email;
    X-KDE-autostart-after=panel
  '';
}
