{
  config,
  pkgs,
  stablePackages,
  inputs,
  ...
}:
{
  home.packages = with pkgs; [
    (inputs.nur.legacyPackages.${pkgs.stdenv.hostPlatform.system}.repos.thomas725.betterbird-bin.overrideAttrs (old: {
      version = "153.2.0esr-bb8";
      src = pkgs.fetchurl {
        url = "https://www.betterbird.eu/downloads/LinuxArchive/betterbird-153.2.0esr-bb8.en-US.linux-x86_64.tar.xz";
        hash = "sha256-FC67Y9P4TG1KiCUs7Swt0s5dKOs7CLBfENhB/j1PgAE=";
      };
    }))
    deadbeef-with-plugins
    discord
    betterdiscordctl
    telegram-desktop
    element-desktop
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
