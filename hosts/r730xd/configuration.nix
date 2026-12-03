{
  config,
  lib,
  pkgs,
  ...
}:
let
  stickerFiles = lib.filterAttrs (name: type:
    type == "regular"
    && name != "index.json"
    && !lib.hasPrefix "." name
  ) (builtins.readDir ./stickers);

  stickerEntries = builtins.attrValues (
    builtins.mapAttrs
      (name: _:
        let
          id = builtins.head (builtins.split "\\." name);
        in
        {
          id = id;
          title = id;
          url = "mxc://stickers.derezzed.info/${name}";
        })
      stickerFiles
  );

  indexJson = pkgs.writeText "derezzed-index.json" (builtins.toJSON {
    title = "Derezzed";
    id = "derezzed";
    stickers = stickerEntries;
  });

  derezzedPack = pkgs.runCommand "derezzed-sticker-pack" {} ''
    mkdir -p $out
    cp -r ${./stickers}/. $out/
    cp ${indexJson} $out/index.json
  '';
in
{
  imports = [
    ./hardware-configuration.nix
    ./disko-config.nix
    ../../modules/hardware/dell-poweredge.nix
    ../../modules/roles/server-core.nix
    ../../modules/features/nvidia-headless.nix
    ../../modules/roles/media-node.nix
    ../../modules/roles/storage-node.nix
    ../../modules/features/prometheus-server.nix
    ../../modules/features/prometheus-alerts.nix
    ../../modules/features/drift-monitoring.nix
    ../../modules/features/loki.nix
    ../../modules/features/restic-backup.nix
    ../../modules/features/disk-health.nix
    ../../modules/features/minecraft-fabric.nix
    ../../modules/features/matrix-sticker-picker.nix
  ];

  boot.kernelParams = [ "zfs.zfs_arc_max=6871947636" ];

  networking.hostId = "d2083fdc"; # Required for ZFS

  security.acme.acceptTerms = true;

  services.resolved.enable = true;

  # Re-enable after the PostgreSQL server certificate on r820 is issued by
  # the CA trusted through `postgresCaFile`. The module currently generates a
  # self-signed certificate, which cannot validate against the pfSense root CA.
  # modules.features.prometheus-server.postgresCaFile =
  #   config.sops.secrets.pfsense-root-ca-prometheus.path;

  modules.features.prometheus-server.haproxyScrapeTarget = "192.168.1.1:8404";

  modules.features.drift-monitoring.enable = true;

  modules.features.static-site.enable = true;
  modules.features.radio.enable = true;
  modules.features.radio.stations = {
    vaporwave = "/mnt/media/music/vaporwave";
    eurobeat = "/mnt/media/music/eurobeat";
    maidcore = "/mnt/media/music/maidcore";
  };
  modules.features.radio-visualizer.enable = true;
  modules.features.vaultwarden.enable = true;
  modules.features.peertube.enable = true;

  # Serve the Derezzed sticker pack from a declarative Nix derivation. The
  # Maunium module cannot realise local sticker paths under
  # `nix flake check --no-build`, so the pack is built by Nix and served
  # directly by nginx instead.
  services.nginx.virtualHosts."stickers.derezzed.info".locations = {
    "/_matrix/media/r0/download/stickers.derezzed.info/" = {
      alias = lib.mkForce "${derezzedPack}/";
    };

    "/derezzed/" = {
      alias = "${derezzedPack}/";
    };
  };

  # Keep the Maunium module's Nix-managed pack list empty. The Derezzed pack
  # is built and served directly from the derivation above.
  services.maunium-stickerpicker.instances.default.stickerPacks = [ ];

  # Fabric modded Minecraft server. The firewall remains closed until
  # explicitly enabled; use the LAN or VPN interface for access.
  modules.features.minecraft-fabric = {
    enable = true;
    openFirewall = false;
    maximumMemory = "6144M";
  };

  # Tesla P40 hardware encoding for Jellyfin (NVENC/NVDEC).
  services.jellyfin.hardwareAcceleration = {
    enable = true;
    type = "nvenc";
    device = "/dev/dri/renderD128";
  };

  # GPU device access for the media services. Group membership is declared on
  # the groups so this host never redefines users owned by upstream modules.
  users.groups.video.members = [
    "jellyfin"
    "peertube"
  ];
  users.groups.render.members = [
    "jellyfin"
    "peertube"
  ];

  # PeerTube runs as a hardened service; allow it to reach the NVIDIA device
  # nodes so ffmpeg can use NVENC.
  systemd.services.peertube.serviceConfig = {
    PrivateDevices = lib.mkForce false;
    DeviceAllow = [
      "char-nvidia rw"
      "char-nvidiactl rw"
      "char-nvidia-uvm rw"
      "char-nvidia-caps rw"
      "char-drm rw"
    ];
  };

  modules.features.restic-backup = {
    enable = true;

    jobs.peertube-media = {
      repository = "/var/lib/restic-backup/repo";
      paths = [ "/var/lib/peertube/storage" ];
      schedule = "*-*-* 02:00:00";
      randomizedDelay = "15m";
    };

    jobs.matrix-media = {
      repository = "/var/lib/restic-backup/repo";
      paths = [ "/var/lib/matrix-synapse" ];
      schedule = "*-*-* 02:30:00";
      randomizedDelay = "15m";
    };

    jobs.vaultwarden-data = {
      repository = "/var/lib/restic-backup/repo";
      paths = [ "/var/lib/vaultwarden" ];
      schedule = "*-*-* 02:30:00";
      randomizedDelay = "15m";
    };

    jobs.minecraft-fabric = {
      repository = "/var/lib/restic-backup/repo";
      paths = [ "/var/lib/minecraft/fabric" ];
      schedule = "*-*-* 03:00:00";
      randomizedDelay = "15m";
    };
  };

  services.nixlab.loki = {
    enable = true;
    listenAddress = config.networking.fleet.r730xd.ip;
  };

  services.nixlab.grafana.lokiUrl = "http://${config.networking.fleet.r730xd.ip}:3100";

  modules.features.disk-health = {
    enable = true;

    devices = [
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
      { path = "/dev/disk/by-id/wwn-0x5000c5007f451a73"; }
    ];
  };
}
