{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  # Lutris and LibreOffice-qt come from stable. Lutris does not evaluate
  # without allowUnfree.
  stablePkgs = import inputs.nixpkgs-stable {
    inherit (pkgs.stdenv.hostPlatform) system;
    config.allowUnfree = true;
  };
in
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
    # Pin the profile by name: a new store path changes the per-install default
    # in profiles.ini, which makes Betterbird start a fresh profile after updates.
    (symlinkJoin {
      name = "betterbird-default-profile";
      paths = [ nur.repos.foolnotion.betterbird ];
      nativeBuildInputs = [ makeWrapper ];
      postBuild = ''
        wrapProgram $out/bin/betterbird --add-flags "-P default"
      '';
    })
    deadbeef-with-plugins
    discord
    betterdiscordctl
    telegram-desktop
    # Plasma 6 unlocks KWallet6 via ksecretd. Element must use the same backend.
    (element-desktop.override { commandLineArgs = "--password-store=kwallet6"; })
    mpv
    yt-dlp
    ffmpeg
    obsidian
    # TODO: re-enable anki once nixpkgs fixes its offline uv build (orjson now
    # depends on meteorjson, which is missing from the vendored cache).
    # anki
    xournalpp
    librewolf
    gimp
    krita
    blender
    qbittorrent
    inkscape
    super-slicer
    davinci-resolve
    stablePkgs.libreoffice-qt
    texliveFull
    qalculate-gtk
    hunspell
    hunspellDicts.en_US
    hyphenDicts.en_US
    stablePkgs.lutris
    heroic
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
    inputs.pulsemeeter.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];
}
