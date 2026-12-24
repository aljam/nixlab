{
  config,
  lib,
  pkgs,
  ...
}:

# Native PC ports and recompilations of Pokémon games. None of these packages
# ships game data: each one asks for the user's own ROM or disc image at runtime.
let
  cfg = config.modules.features.recomps;

  gen1recomp = pkgs.stdenvNoCC.mkDerivation {
    pname = "gen1recomp";
    inherit (cfg.gen1) version;

    src = pkgs.fetchurl {
      url =
        "https://github.com/bryanthaboi/gen1recomp/releases/download/"
        + "v${cfg.gen1.version}/gen1recomp-${cfg.gen1.version}.love";
      inherit (cfg.gen1) hash;
    };

    nativeBuildInputs = [
      pkgs.makeWrapper
    ];

    dontUnpack = true;

    installPhase = ''
      install -Dm644 "$src" \
        "$out/share/gen1recomp/gen1recomp.love"

      makeWrapper ${pkgs.love}/bin/love "$out/bin/gen1recomp" \
        --add-flags "$out/share/gen1recomp/gen1recomp.love"

      install -Dm644 ${gen1recompDesktop}/share/applications/gen1recomp.desktop \
        "$out/share/applications/gen1recomp.desktop"
    '';
  };

  gen1recompDesktop = pkgs.makeDesktopItem {
    name = "gen1recomp";
    desktopName = "Gen1Recomp";
    genericName = "Pokémon Recompilation";
    comment = "Fan-made native LÖVE recreation of Pokémon Gen 1, 2 and 3";
    exec = "gen1recomp";
    categories = [ "Game" ];
    keywords = [
      "game"
      "pokemon"
      "love"
      "recomp"
      "rpg"
      "nintendo"
      "emulation"
    ];
  };

  gen2recomp = pkgs.stdenvNoCC.mkDerivation {
    pname = "gen2recomp";
    inherit (cfg.gen2) version;

    src = pkgs.fetchurl {
      url =
        "https://github.com/UNDERdecoded/Gen2Recomped/releases/download/"
        + "v${cfg.gen2.version}/Gen2Recomped-${cfg.gen2.version}.love";
      inherit (cfg.gen2) hash;
    };

    nativeBuildInputs = [
      pkgs.makeWrapper
    ];

    dontUnpack = true;

    installPhase = ''
      install -Dm644 "$src" \
        "$out/share/gen2recomp/gen2recomp.love"

      makeWrapper ${pkgs.love}/bin/love "$out/bin/gen2recomp" \
        --add-flags "$out/share/gen2recomp/gen2recomp.love"

      install -Dm644 ${gen2recompDesktop}/share/applications/gen2recomp.desktop \
        "$out/share/applications/gen2recomp.desktop"
    '';
  };

  gen2recompDesktop = pkgs.makeDesktopItem {
    name = "gen2recomp";
    desktopName = "Gen2Recomped";
    genericName = "Pokémon Recompilation";
    comment = "Fan-made native LÖVE recreation of Pokémon Gen 2 and later games";
    exec = "gen2recomp";
    categories = [ "Game" ];
    keywords = [
      "game"
      "pokemon"
      "love"
      "recomp"
      "rpg"
      "nintendo"
      "emulation"
    ];
  };

  # Libraries SDL3 loads with dlopen. They go in buildInputs so auto-patchelf
  # adds them to SDL3's RUNPATH; the GPU driver libraries come from
  # /run/opengl-driver at run time.
  pokemonXdLibs = [
    pkgs.alsa-lib
    pkgs.dbus
    pkgs.libdecor
    pkgs.libglvnd
    pkgs.libpulseaudio
    pkgs.libx11
    pkgs.libxcursor
    pkgs.libxext
    pkgs.libxfixes
    pkgs.libxi
    pkgs.libxkbcommon
    pkgs.libxrandr
    pkgs.libxscrnsaver
    pkgs.libxtst
    pkgs.pipewire
    pkgs.systemd
    pkgs.vulkan-loader
    pkgs.wayland
  ];

  # The upstream Linux build is a prebuilt tree patched to run on NixOS.
  pokemonXd = pkgs.stdenv.mkDerivation {
    pname = "pokemon-xd-pc";
    inherit (cfg.pokemonXd) version;

    src = pkgs.fetchurl {
      url =
        "https://github.com/imyourhuckleberryponcho/Pokemon-XD-PC-Port/releases/download/"
        + "v${cfg.pokemonXd.version}/Pokemon-XD-PC-${cfg.pokemonXd.version}-linux.tar.gz";
      inherit (cfg.pokemonXd) hash;
    };

    sourceRoot = "Pokemon XD PC ${cfg.pokemonXd.version} - Linux";

    nativeBuildInputs = [
      pkgs.autoPatchelfHook
      pkgs.makeWrapper
    ];

    buildInputs = [
      pkgs.stdenv.cc.cc.lib
      pkgs.zlib
    ]
    ++ pokemonXdLibs;

    # SDL3 probes for the Steam API and the legacy GLES 1 library; neither is needed.
    autoPatchelfIgnoreMissingDeps = [
      "libsteam_api.so"
      "libGLES_CM.so.1"
    ];

    dontConfigure = true;
    dontBuild = true;

    installPhase = ''
      runHook preInstall

      mkdir -p "$out/share/pokemon-xd"
      cp -r game "Pokemon XD Launcher.sh" "$out/share/pokemon-xd/"

      makeWrapper "$out/share/pokemon-xd/Pokemon XD Launcher.sh" "$out/bin/pokemon-xd" \
        --prefix PATH : ${
          lib.makeBinPath [
            pkgs.coreutils
            pkgs.gnused
            pkgs.xdg-utils
            pkgs.zenity
          ]
        } \
        --prefix LD_LIBRARY_PATH : /run/opengl-driver/lib

      install -Dm644 game/icon.png \
        "$out/share/icons/hicolor/256x256/apps/pokemon-xd.png"
      install -Dm644 ${pokemonXdDesktop}/share/applications/pokemon-xd.desktop \
        "$out/share/applications/pokemon-xd.desktop"

      runHook postInstall
    '';

    meta = {
      description = "Native PC port of Pokémon XD: Gale of Darkness (bring your own disc image)";
      homepage = "https://github.com/imyourhuckleberryponcho/Pokemon-XD-PC-Port";
      license = lib.licenses.mit;
      platforms = [ "x86_64-linux" ];
      sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
      mainProgram = "pokemon-xd";
    };
  };

  pokemonXdDesktop = pkgs.makeDesktopItem {
    name = "pokemon-xd";
    desktopName = "Pokémon XD PC";
    genericName = "Pokémon XD: Gale of Darkness PC port";
    comment = "Native PC port of Pokémon XD: Gale of Darkness (needs your own USA disc image)";
    exec = "pokemon-xd";
    icon = "pokemon-xd";
    categories = [ "Game" ];
    keywords = [
      "game"
      "pokemon"
      "gamecube"
      "recomp"
      "rpg"
      "nintendo"
    ];
  };

  appOptions = name: version: hash: {
    enable = lib.mkEnableOption name;

    version = lib.mkOption {
      type = lib.types.str;
      default = version;
      description = "${name} release to install.";
    };

    hash = lib.mkOption {
      type = lib.types.str;
      default = hash;
      description = "SRI hash of the ${name} release file; update it together with the version.";
    };
  };
in
{
  options.modules.features.recomps = {
    # Verified with:
    # nix store prefetch-file --json \
    # 'https://github.com/bryanthaboi/gen1recomp/releases/download/v0.4.20/gen1recomp-0.4.20.love'
    gen1 = appOptions "Gen1Recomp" "0.4.20" "sha256-xb42RoCFOsn8VofyGwHwVd3ABbiGXNrMzqFTVUV40aw=";

    # Verified with:
    # nix store prefetch-file --json \
    # 'https://github.com/UNDERdecoded/Gen2Recomped/releases/download/v0.8.81/Gen2Recomped-0.8.81.love'
    gen2 = appOptions "Gen2Recomped" "0.8.81" "sha256-jsUCrTPnMkwZYDB7Uuf/9SbXB0usiCj0YuQx5owOYQo=";

    # Verified with:
    # nix store prefetch-file --json \
    # 'https://github.com/imyourhuckleberryponcho/Pokemon-XD-PC-Port/releases/download/v0.9.19/Pokemon-XD-PC-0.9.19-linux.tar.gz'
    pokemonXd =
      appOptions "Pokémon XD PC port" "0.9.19"
        "sha256-LjafTpkY7jq4ntrXrDlB32iw/gSnMkx+0hHp5BxRSPg=";
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.gen1.enable {
      environment.systemPackages = [ gen1recomp ];
    })
    (lib.mkIf cfg.gen2.enable {
      environment.systemPackages = [ gen2recomp ];
    })
    (lib.mkIf cfg.pokemonXd.enable {
      environment.systemPackages = [ pokemonXd ];
    })
  ];
}
