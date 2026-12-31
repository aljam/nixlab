{
  lib,
  config,
  ...
}:
let
  subnets = {
    lan = "192.168.1";
    nas = "192.168.2";
    management = "127.0.0.0/8";
  };

  domains = {
    primary = "derezzed.info";
    fuwa = "fuwa.space";
    cybal = "cybal.org";
    netrunner = "netrunner.dev";
    glow_net = "glowrunner.network";
    glow_dev = "glowrunner.dev";
    glow_xyz = "glowrunner.xyz";
  };

  fleet = {
    navi = {
      ip = "100.105.143.108";
      lanIp = "192.168.2.252";
    };
    oryx = {
      ip = "100.83.220.18";
      lanIp = "192.168.2.253";
    };
    r820 = {
      ip = "${subnets.lan}.4";
    };
    r730 = {
      ip = "${subnets.lan}.3";
      zpool = "r730pool";
    };
    r730xd = {
      ip = "${subnets.lan}.2";
      zpool = "mediapool";
    };
    proxy = {
      ip = "${subnets.lan}.1";
    };
    nas = {
      ip = "${subnets.nas}.10";
    };
  };

  fleetIps = lib.filter (ip: ip != null) (lib.mapAttrsToList (_: host: host.ip or null) fleet);

  duplicateIps = lib.subtractLists (lib.unique fleetIps) fleetIps;

  allowedIpPrefixes = [
    "${subnets.lan}."
    "${subnets.nas}."
    "100."
  ];

  invalidIps = lib.filter (ip: !lib.any (prefix: lib.hasPrefix prefix ip) allowedIpPrefixes) fleetIps;

  # Authoritative list of TCP ports that must never be exposed through the
  # HAProxy backend allowlist.
  #
  # A feature module may retain a service-specific assertion when its error
  # message is materially clearer, but it must not introduce a second,
  # divergent definition of “internal-only.”
  internalOnlyPorts = [
    5432 # PostgreSQL
    9090 # Prometheus
    9100 # Node Exporter
    9115 # Prometheus Blackbox exporter
    9093 # Alertmanager
    3100 # Loki
    3493 # NUT upsd
    9199 # Prometheus NUT exporter
    2283 # Immich (loopback; nginx on port 80)
    8099 # SearXNG (loopback; nginx on port 80)
    8384 # Syncthing GUI (loopback)
    28981 # Paperless (loopback; Kanidm forward-auth nginx)
    8085 # Miniflux (loopback; Kanidm forward-auth nginx)
    9091 # Linkding (loopback; Kanidm forward-auth nginx)
    8082 # Homepage (loopback; Kanidm forward-auth nginx)
    8989 # Sonarr (loopback; Kanidm forward-auth nginx)
    7878 # Radarr (loopback; Kanidm forward-auth nginx)
    9696 # Prowlarr (loopback; Kanidm forward-auth nginx)
    8686 # Lidarr (loopback; Kanidm forward-auth nginx)
    6767 # Bazarr (loopback; Kanidm forward-auth nginx)
    7474 # Autobrr (loopback; Kanidm forward-auth nginx)
    11011 # Cleanuparr (loopback; Kanidm forward-auth nginx)
    8080 # qBittorrent web UI (loopback; Kanidm forward-auth nginx)
    3001 # Uptime Kuma (loopback; Kanidm forward-auth nginx)
  ];

  exposedInternalPorts = lib.intersectLists internalOnlyPorts config.networking.proxyBackendPorts;
in
{
  options.networking = {
    fleet = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            ip = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Static service address for the host, if any.";
            };

            lanIp = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Static LAN address for the host, if any. Use this for services that must remain reachable without relying on Tailscale routing.";
            };

            zpool = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Primary ZFS pool for the host, if any.";
            };
          };
        }
      );
      description = "Static metadata for hosts in the fleet, such as service IPs and ZFS pools.";
    };

    subnets = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      description = "Named network prefixes used by the fleet configuration.";
    };

    # Named myDomain to avoid conflicting with NixOS's networking.domain.
    myDomain = lib.mkOption {
      type = lib.types.str;
      description = "Primary DNS domain used by hosts in the fleet.";
    };

    domains = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      description = "Named DNS domains available to service configuration.";
    };

    monitoringServer = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = "r730xd";
      description = "Fleet host running the Prometheus server.";
    };

    proxyBackendPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [ ];
      description = "TCP ports reachable from the pfSense HAProxy backend. Feature modules append their own ports.";
    };

    ssoProtectedPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [ ];
      description = ''
        App ports that are served only through the Kanidm forward-auth nginx
        (sso-forward-auth.nix). The HAProxy firewall rule leaves them out even
        when a module lists them in proxyBackendPorts, so the gateway cannot
        reach an app directly and skip sign-in.
      '';
    };

    sshAllowedSources = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "${subnets.lan}.0/24"
        "100.64.0.0/10"
      ];
      description = ''
        IPv4 sources allowed to reach SSH: the home LAN and the Tailscale range.
        Used by the firewall rule for port 22 and by the deploy key's `from=`.
      '';
    };

    internalOnlyPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      readOnly = true;
      description = "Ports that must never be exposed through the HAProxy backend allowlist.";
    };
  };

  config.networking = {
    inherit fleet subnets domains;
    myDomain = domains.primary;
    internalOnlyPorts = internalOnlyPorts;
  };

  config.assertions = [
    {
      assertion = duplicateIps == [ ];
      message = "Fleet host IPs must be unique. Duplicates: ${lib.concatStringsSep ", " duplicateIps}";
    }
    {
      assertion = invalidIps == [ ];
      message = "Fleet host IPs must belong to an allowed subnet (${lib.concatStringsSep ", " invalidIps})";
    }
    {
      assertion = exposedInternalPorts == [ ];
      message = "Internal-only services must not be exposed through the HAProxy backend allowlist. Exposed ports: ${
        lib.concatMapStringsSep ", " toString exposedInternalPorts
      }";
    }
  ];
}
