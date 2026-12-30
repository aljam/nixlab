{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.modules.features.gaming.enable =
    lib.mkEnableOption "Steam, Sunshine, and desktop gaming tools";

  config = lib.mkIf config.modules.features.gaming.enable {
    hardware.steam-hardware.enable = true;
    environment.sessionVariables = {
      STEAM_EXTRA_COMPAT_TOOLS_PATHS = "$HOME/.steam/root/compatibilitytools.d";
    };
    assertions = [
      {
        assertion = config.modules.features.power-profiles.enable or false;
        message = "modules.features.gaming requires modules.features.power-profiles.";
      }
    ];

    programs.gamemode = {
      enable = true;

      settings = {
        general.renice = 10;

        custom = {
          start = "${lib.getExe pkgs.power-profiles-daemon} set performance";
          end = "${lib.getExe pkgs.power-profiles-daemon} set balanced";
        };
      };
    };

    programs.gamescope = {
      enable = true;
      enableWsi = true;
    };
    programs.steam = {
      enable = true;
      remotePlay.openFirewall = false;
      dedicatedServer.openFirewall = false;
      localNetworkGameTransfers.openFirewall = false;
      extraCompatPackages = with pkgs; [
        proton-ge-bin
        # TEMP: NUR pins an outdated hash for the re-uploaded 11.0-20261204 asset.
        # Remove once VlaDexa/nur-packages updates pkgs/proton-cachyos.
        (nur.repos.vladexa.proton-cachyos.overrideAttrs (old: {
          src = old.src.overrideAttrs (_: {
            outputHash = "sha256-U2p6IaV8oX824j2lVS1gv3V2vTn0OmrxgxSj5HFbWBU=";
          });
        }))
      ];
      protontricks.enable = true;
      gamescopeSession.enable = true;
      gamescopeSession.args = [
        "--hdr-enabled"
        "--mangoapp"
      ];
    };

    environment.systemPackages = with pkgs; [
      mangohud
      protonup-qt
      prismlauncher
      openarena
      moonlight-qt
      goverlay
    ];

    # Sunshine, the game streaming host for Moonlight (for example on the Steam
    # Deck). capSysAdmin adds the setcap wrapper that KMS capture needs on
    # Wayland. It starts with the graphical session and pairs through its web
    # UI at https://localhost:47990.
    #
    # Its ports (base 47989: TCP 47984, 47989, 47990, 48010; UDP 47998-48000,
    # 48002, 48010) are not opened with openFirewall, which would open them on
    # every interface. Like SSH (ssh.nix), they accept only the LAN and
    # Tailscale sources in networking.sshAllowedSources. Desktops use iptables.
    # Steam Remote Play, Source Dedicated Server, and LAN game transfers use
    # the same source list: TCP 27015, 27036, 27037, 27040 and UDP 10400,
    # 10401, 27015, 27031-27036.
    services.sunshine = {
      enable = true;
      capSysAdmin = true;
      autoStart = true;
      openFirewall = false;
    };
    networking.firewall.extraCommands =
      let
        sources = config.networking.sshAllowedSources;
        rule =
          proto: ports: s:
          "iptables -A nixos-fw -p ${proto} -s ${s} -m multiport --dports ${ports} -j nixos-fw-accept";
      in
      lib.concatMapStringsSep "\n" (
        s:
        lib.concatMapStringsSep "\n" (r: r s) [
          (rule "tcp" "47984,47989,47990,48010")
          (rule "udp" "47998:48000,48002,48010")
          (rule "tcp" "27015,27036,27037,27040")
          (rule "udp" "10400,10401,27015,27031:27036")
        ]
      ) sources;

    boot.kernel.sysctl = {
      "vm.max_map_count" = 2147483642; # required by many Proton titles / DX12
      "vm.swappiness" = 10;
      "net.core.rmem_max" = 2500000; # helps Steam downloads
    };
    hardware.xpadneo.enable = true; # Xbox controllers over BT
    programs.gamescope.capSysNice = true;
  };
}
