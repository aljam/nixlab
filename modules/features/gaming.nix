{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

{
  hardware.steam-hardware.enable = true;
  environment.sessionVariables = {
    STEAM_EXTRA_COMPAT_TOOLS_PATHS = "$HOME/.steam/root/compatibilitytools.d";
  };
  programs.gamemode = {
    enable = true;
  };

  programs.gamescope = {
    enable = true;
    enableWsi = true;
  };
  programs.steam = {
    enable = true;
    remotePlay.openFirewall = true;
    dedicatedServer.openFirewall = true;
    localNetworkGameTransfers.openFirewall = true;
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
    lutris
    prismlauncher
    openarena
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
      ]
    ) sources;

  programs.gamemode.settings.general.renice = 10;
  boot.kernel.sysctl = {
    "vm.max_map_count" = 2147483642; # required by many Proton titles / DX12
    "vm.swappiness" = 10;
    "net.core.rmem_max" = 2500000; # helps Steam downloads
  };
  services.scx-loader.enable = true; # sched_ext, pairs well with your CachyOS kernel
  hardware.xpadneo.enable = true; # Xbox controllers over BT
  programs.gamescope.capSysNice = true;

  hardware.graphics.enable32Bit = true;
}
