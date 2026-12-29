{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  stickerFiles = lib.filterAttrs (
    name: type:
    type == "regular"
    && name != "index.json"
    && name != "mxc-map.json"
    && name != "picker.html"
    && !lib.hasPrefix "." name
  ) (builtins.readDir ./stickers);

  mxcMap =
    if builtins.pathExists ./stickers/mxc-map.json then
      builtins.fromJSON (builtins.readFile ./stickers/mxc-map.json)
    else
      { };

  stickerEntries = builtins.attrValues (
    builtins.mapAttrs (
      name: _:
      let
        id = builtins.head (builtins.split "\\." name);
        mxc = (mxcMap.${name} or { }).mxc or null;
      in
      {
        id = id;
        title = id;
        display = "https://stickers.derezzed.info/${name}";
        url = "https://stickers.derezzed.info/${name}";
      }
    ) stickerFiles
  );

  indexJson = pkgs.writeText "derezzed-index.json" (
    builtins.toJSON {
      title = "Derezzed";
      id = "derezzed";
      stickers = stickerEntries;
    }
  );

  derezzedPack = pkgs.runCommand "derezzed-sticker-pack" { } ''
    mkdir -p $out
    cp -r ${./stickers}/. $out/
    cp ${indexJson} $out/index.json
  '';
in
{
  imports = [
    inputs.disko.nixosModules.disko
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
    ../../modules/features/minecraft-fabric.nix
    ../../modules/features/urbit.nix
    ../../modules/features/ups.nix
    ../../modules/features/sso-forward-auth.nix
    ../../modules/features/searxng.nix
    ../../modules/features/immich.nix
    ../../modules/features/paperless.nix
    ../../modules/features/miniflux.nix
    ../../modules/features/uptime-kuma.nix
    ../../modules/features/linkding.nix
    ../../modules/features/syncthing.nix
  ];

  # Shuts down when the UPS on r820 signals a forced shutdown.
  modules.features.ups = {
    enable = true;
    role = "secondary";
  };

  boot.kernelParams = [ "zfs.zfs_arc_max=6871947636" ];

  networking.hostId = "d2083fdc"; # Required for ZFS

  networking.proxyBackendPorts = [ 80 ];

  # photos, search, and stickers inherit this default. HAProxy reaches port 80
  # at the fleet address; nothing on this host talks to nginx on 127.0.0.1:80.
  services.nginx.defaultListenAddresses = [ config.networking.servicesBindAddress ];

  services.resolved.enable = true;

  modules.features.prometheus-server = {
    enable = true;
    haproxyScrapeTarget = "${config.networking.fleet.proxy.ip}:8404";
  };
  modules.features.prometheus-alerts.enable = true;
  modules.features.nvidia-headless.enable = true;
  modules.features.urbit.enable = true;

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
  modules.features.searxng.enable = true;
  modules.features.immich.enable = true;
  modules.features.paperless.enable = true;
  modules.features.miniflux.enable = true;
  modules.features.uptime-kuma.enable = true;
  modules.features.linkding.enable = true;

  # Always-on sync hub. Data lives on mediapool/media next to Immich.
  modules.features.syncthing = {
    enable = true;
    dataDir = "/mnt/media/syncthing";
    obsidianVault = "/mnt/media/syncthing/Obsidian";
  };

  services.nginx.virtualHosts."stickers.derezzed.info".locations = {
    "/_matrix/media/r0/download/stickers.derezzed.info/" = {
      alias = "${derezzedPack}/";
    };
    "/" = {
      alias = "${derezzedPack}/";
    };
  };

  modules.features.minecraft-fabric = {
    enable = false;
    openFirewall = false;
    maximumMemory = "6144M";
  };

  services.jellyfin.hardwareAcceleration = {
    enable = true;
    type = "nvenc";
    device = "/dev/dri/renderD128";
  };

  systemd.services.peertube.serviceConfig = {
    PrivateDevices = lib.mkForce false;
    DeviceAllow = [
      "char-nvidia rw"
      "char-nvidiactl rw"
      "char-nvidia-caps rw"
      "char-nvidia-drm rw"
    ];
  };

  modules.features.restic-backup = {
    enable = true;

    jobs.peertube-media = {
      paths = [ "/var/lib/peertube/storage" ];
      schedule = "*-*-* 02:00:00";
      randomizedDelay = "15m";
    };
    jobs.matrix-media = {
      paths = [ "/var/lib/matrix-synapse" ];
      schedule = "*-*-* 02:30:00";
      randomizedDelay = "15m";
    };
    jobs.vaultwarden-data = {
      paths = [ "/var/lib/vaultwarden" ];
      schedule = "*-*-* 02:30:00";
      randomizedDelay = "15m";
    };
    # minecraft-data job removed: minecraft-fabric is disabled and its data
    # directory does not exist. Re-add it when the server is enabled.
    # Photos, profile images, library and Immich's own database dumps.
    # Thumbnails and transcoded videos are left out; Immich regenerates them.
    jobs.immich = {
      paths = [ "/mnt/media/immich" ];
      excludes = [
        "/mnt/media/immich/thumbs"
        "/mnt/media/immich/encoded-video"
      ];
      schedule = "*-*-* 03:00:00";
      randomizedDelay = "15m";
    };
    # Documents, search index, SQLite data and Paperless's own exporter output.
    jobs.paperless = {
      paths = [ "/mnt/media/paperless" ];
      schedule = "*-*-* 03:30:00";
      randomizedDelay = "15m";
    };
    jobs.syncthing = {
      paths = [ "/mnt/media/syncthing" ];
      schedule = "*-*-* 03:15:00";
      randomizedDelay = "15m";
    };
    # Dump only the Miniflux database. Immich's own dumps stay in the
    # immich job; postgres.nix is r820-only and would dump every local DB.
    jobs.miniflux = {
      paths = [ "/var/lib/restic-backup/miniflux" ];
      requires = [ "postgresql.service" ];
      after = [ "postgresql.service" ];
      runtimePackages = [ pkgs.postgresql ];
      schedule = "*-*-* 03:45:00";
      randomizedDelay = "15m";

      preBackupScript = ''
        dumpDir=/var/lib/restic-backup/miniflux

        install -d -m 0730 "$dumpDir"
        chown postgres:restic-backup "$dumpDir"
        chmod 0730 "$dumpDir"

        dump="$dumpDir/miniflux.dump"
        temporary="''${dump}.tmp"

        runuser -u postgres -- pg_dump --dbname=miniflux --format=custom --file="$temporary"
        chown restic-backup:restic-backup "$temporary"
        chmod 0600 "$temporary"
        mv "$temporary" "$dump"
      '';
    };
    # DynamicUser stores the real SQLite files under /var/lib/private.
    # /var/lib/uptime-kuma is a symlink, and restic does not follow it.
    jobs.uptime-kuma = {
      paths = [ "/var/lib/private/uptime-kuma" ];
      schedule = "*-*-* 03:45:00";
      randomizedDelay = "15m";
    };
    jobs.linkding = {
      paths = [ "/var/lib/linkding" ];
      schedule = "*-*-* 03:45:00";
      randomizedDelay = "15m";
    };
  };

  services.nixlab.loki = {
    enable = true;
    listenAddress = config.networking.fleet.r730xd.ip;
  };

  services.nixlab.grafana.lokiUrl = "http://${config.networking.fleet.r730xd.ip}:3100";

  # "Sign in with Kanidm" (Kanidm runs on r820, docs/runbooks/sso.md).
  services.nixlab.grafana.kanidmUrl = "https://auth.${config.networking.myDomain}";

  # Kanidm sign-in in front of Homepage, the *arr apps, Paperless, Miniflux,
  # Uptime Kuma and Linkding, which have no Kanidm OIDC client in this flake
  # (docs/runbooks/sso.md). Ports as in homepage.nix, servarr.nix,
  # cleanuparr.nix, paperless.nix, miniflux.nix, uptime-kuma.nix and
  # linkding.nix. Seerr is left out: its users sign in with their Jellyfin
  # accounts.
  modules.features.sso-forward-auth = {
    enable = true;
    upstreams = {
      home = 8082;
      sonarr = 8989;
      radarr = 7878;
      prowlarr = 9696;
      lidarr = 8686;
      bazarr = 6767;
      autobrr = 7474;
      cleanuparr = 11011;
      qb = 8080;
      paperless = 28981;
      miniflux = 8085;
      status = 3001;
      bookmarks = 9091;
    };
  };

  # Rollback of a bad nightly upgrade (modules/features/upgrade-rollback.nix).
  # Setting criticalUnits replaces the derived list, so it is repeated here
  # together with the services it misses. minecraft-server-fabric is left
  # out on purpose: it crash-loops because the server was never initialised.
  # The media stack (servarr, downloaders, radio, urbit) is left out too: a
  # failure there does not mean the upgrade broke the host.
  modules.features.upgrade-rollback = {
    enable = true;
    criticalUnits = [
      "sshd.service"
      "upsmon.service"
      "matrix-synapse.service"
      "prometheus.service"
      "nginx.service"
      "grafana.service"
      "loki.service"
      "vaultwarden.service"
      "jellyfin.service"
      "alertmanager.service"
      "ntfy-alert-relay.service"
      "peertube.service"
      "redis-peertube.service"
      "podman-livekit.service"
      "podman-lk-jwt-service.service"
    ];
  };

  modules.features.sanoid = {
    enable = true;

    datasets = {
      "mediapool/root" = {
        useTemplate = [ "storage" ];
        recursive = true;
      };
      "mediapool/media" = {
        useTemplate = [ "storage" ];
        recursive = true;
      };
    };
  };
}
