{
  config,
  pkgs,
  stablePackages,
  inputs,
  ...
}:
let
  # Backport of NixOS/nixpkgs#596428 (merged to master 2026-12-02, not yet in
  # nixos-unstable). Discord 1.0.170+ only loads its desktop modules when
  # build_info.json sets localModulesRoot, otherwise it dies with
  # "Cannot find module 'discord_desktop_core'". Drop this once the locked
  # nixpkgs contains the PR.
  discord = pkgs.discord.override {
    unwrappedDiscord = pkgs.discord.unwrappedDiscord.overrideAttrs (old: {
      nativeBuildInputs = old.nativeBuildInputs ++ [ pkgs.jq ];
      postInstall = (old.postInstall or "") + ''
        for app in $out/opt/*/; do
          jq --arg root "''${app}modules" '. + { disableUpdater: true, localModulesRoot: $root }' \\
            "$app/resources/build_info.json" > build_info.json
          install -m444 build_info.json "$app/resources/build_info.json"
        done
      '';
    });
  };
in
{
  home.packages = with pkgs; [
    inputs.nur.legacyPackages.${pkgs.stdenv.hostPlatform.system}.repos.mio.betterbird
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
