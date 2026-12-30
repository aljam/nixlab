{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.servarr;
  bindAddress = config.networking.servicesBindAddress;
  jellyfinBindAddresses = lib.unique [
    bindAddress
    "127.0.0.1"
  ];
  jellyfinNetworkXml = "${config.services.jellyfin.configDir}/network.xml";
  jellyfinBindScript = pkgs.writeText "jellyfin-bind-addresses.py" ''
    import sys
    import xml.etree.ElementTree as ET

    path = sys.argv[1]
    addresses = sys.argv[2:]

    try:
        tree = ET.parse(path)
        root = tree.getroot()
    except FileNotFoundError:
        root = ET.Element("NetworkConfiguration")
        tree = ET.ElementTree(root)

    for child in list(root):
        if child.tag == "LocalNetworkAddresses":
            root.remove(child)

    node = ET.SubElement(root, "LocalNetworkAddresses")
    for address in addresses:
        item = ET.SubElement(node, "string")
        item.text = address

    tree.write(path, encoding="utf-8", xml_declaration=True)
  '';

  serviceDefs = {
    radarr = {
      port = 7878;
      userType = "static";
    };

    sonarr = {
      port = 8989;
      userType = "static";
    };

    lidarr = {
      port = 8686;
      userType = "static";
    };

    bazarr = {
      port = 6767;
      userType = "static";
    };

    prowlarr = {
      port = 9696;
      userType = "dynamic";
    };

    seerr = {
      port = 5055;
      userType = "dynamic";
    };

    jellyfin = {
      port = 8096;
      userType = "static";
    };

    qbittorrent = {
      port = 8080;
      userType = "static";
    };
  };

  staticServices = lib.filterAttrs (_: service: service.userType == "static") serviceDefs;

  dynamicServices = lib.filterAttrs (_: service: service.userType == "dynamic") serviceDefs;

  proxyBackendPorts = config.networking.proxyBackendPorts;

  unexposedServices = lib.filterAttrs (
    _: service: !lib.elem service.port proxyBackendPorts
  ) serviceDefs;

  unexposedServiceNames = lib.attrNames unexposedServices;
in
{
  imports = [
    ./media-storage.nix
  ];

  options.servarr.enable = lib.mkEnableOption "media automation stack";

  config = lib.mkIf cfg.enable {
    networking.proxyBackendPorts = lib.mapAttrsToList (_: service: service.port) serviceDefs;

    services = {
      radarr.enable = true;
      sonarr.enable = true;
      lidarr.enable = true;
      prowlarr.enable = true;

      bazarr = {
        enable = true;
        openFirewall = false;
      };

      seerr = {
        enable = true;
        openFirewall = false;
      };

      # Shoko Server 5.3.3 calls ListenAnyIP and does not read
      # ASPNETCORE_URLS, so the bind cannot be narrowed here. Keep 8111
      # off proxyBackendPorts and allowedTCPPorts.
      shoko.enable = true;
      shoko.openFirewall = false;

      jellyfin = {
        enable = true;
        group = "media";
      };

      qbittorrent = {
        enable = true;
        webuiPort = serviceDefs.qbittorrent.port;
      };
    };

    # Inbound BitTorrent swarm port. This is the only port in the stack that is
    # deliberately reachable from outside the gateway; without it qBittorrent can
    # only make outbound connections.
    networking.firewall.allowedTCPPorts = [ 6881 ];
    networking.firewall.allowedUDPPorts = [ 6881 ];

    # Shared access to /mnt/media. Declaring membership on the group (rather
    # than `users.users.<name>.extraGroups`) means this module never has to
    # define a user that an upstream service module owns. Shoko is added here
    # because it is intentionally omitted from `serviceDefs` and its LAN-only
    # port must not enter `networking.proxyBackendPorts`.
    users.groups.media.members = [ "shoko" ] ++ lib.attrNames staticServices;

    systemd.services = lib.genAttrs (lib.attrNames serviceDefs) (
      name:
      {
        serviceConfig = {
          # /mnt/media is setgid `media`; a group-writable umask is what makes
          # the shared-ownership scheme work for newly written files.
          UMask = lib.mkForce "0002";
        }
        // lib.optionalAttrs (lib.hasAttr name dynamicServices) {
          SupplementaryGroups = [ "media" ];
        }
        # Every other service here is already sandboxed by its nixpkgs module.
        # Lidarr's module only sets the user, so give it the same settings as
        # the Sonarr and Radarr modules (no ProtectSystem: it writes under
        # /mnt/media).
        // lib.optionalAttrs (name == "lidarr") (
          lib.mapAttrs (_: lib.mkDefault) {
            NoNewPrivileges = true;
            PrivateTmp = true;
            PrivateDevices = true;
            ProtectHome = true;
            ProtectClock = true;
            ProtectHostname = true;
            ProtectKernelLogs = true;
            ProtectKernelModules = true;
            ProtectKernelTunables = true;
            ProtectControlGroups = true;
            ProtectProc = "invisible";
            RestrictSUIDSGID = true;
            RestrictRealtime = true;
            RestrictNamespaces = true;
            LockPersonality = true;
            RemoveIPC = true;
            CapabilityBoundingSet = "";
            SystemCallArchitectures = "native";
            RestrictAddressFamilies = [
              "AF_INET"
              "AF_INET6"
              "AF_UNIX"
            ];
            SystemCallFilter = [
              "@system-service"
              "~@privileged"
              "~@debug"
              "~@mount"
              "@chown"
            ];
          }
        )
        # Reached only through the Kanidm forward-auth nginx (sso-forward-auth.nix).
        # qBittorrent owns its config file, so set just these keys before each start
        # and leave the rest (download paths, credentials) alone. Its login is skipped
        # for connections from localhost, so Kanidm is the only login. Reverse proxy
        # support stays off: it would replace the localhost client address with the
        # forwarded one and bring that login back.
        // lib.optionalAttrs (name == "qbittorrent") {
          ExecStartPre = pkgs.writeShellScript "qbittorrent-sso-webui" ''
            umask 077
            conf="${config.services.qbittorrent.profileDir}/qBittorrent/config/qBittorrent.conf"
            mkdir -p "$(dirname "$conf")"
            touch "$conf"
            ${pkgs.gawk}/bin/awk '
              BEGIN {
                n = split("WebUI\\Address=127.0.0.1 WebUI\\AuthSubnetWhitelistEnabled=true WebUI\\AuthSubnetWhitelist=127.0.0.1/32 WebUI\\ReverseProxySupportEnabled=false", want, " ")
              }
              /^\[/ {
                if (inprefs) flush()
                inprefs = ($0 == "[Preferences]")
                if (inprefs) found = 1
                print
                next
              }
              inprefs {
                for (i = 1; i <= n; i++) {
                  key = substr(want[i], 1, index(want[i], "=") - 1)
                  if (index($0, key "=") == 1) { print want[i]; seen[i] = 1; next }
                }
              }
              { print }
              END {
                if (inprefs) flush()
                else if (!found) { print "[Preferences]"; flush() }
              }
              function flush(   i) {
                for (i = 1; i <= n; i++) if (!(i in seen)) print want[i]
                inprefs = 0
              }
            ' "$conf" > "$conf.tmp"
            mv "$conf.tmp" "$conf"
          '';
        };
      }
      # Seerr has no NixOS bind option; upstream listens on HOST.
      // lib.optionalAttrs (name == "seerr") {
        environment.HOST = bindAddress;
      }
      # Jellyfin has no NixOS bind option and ignores ASPNETCORE_URLS.
      # LocalNetworkAddresses in network.xml is the documented bind list.
      // lib.optionalAttrs (name == "jellyfin") {
        preStart = ''
          ${pkgs.python3}/bin/python3 ${jellyfinBindScript} ${lib.escapeShellArg jellyfinNetworkXml} ${lib.escapeShellArgs jellyfinBindAddresses}
        '';
      }
    );

    assertions = [
      # Shoko is intentionally LAN-only. It must not become reachable through
      # the HAProxy backend allowlist.
      {
        assertion = !(lib.elem 8111 proxyBackendPorts);
        message = "Shoko must remain LAN-only and must not be exposed through the HAProxy backend allowlist.";
      }
      {
        assertion = !(lib.elem 8111 config.networking.firewall.allowedTCPPorts);
        message = "Shoko port 8111 must stay off allowedTCPPorts because the server listens on every interface.";
      }

      # Every declared media-stack service must have an explicit proxy exposure
      # entry. This prevents a service from silently disappearing from the
      # HAProxy allowlist after a port or service change.
      {
        assertion = unexposedServices == { };
        message =
          "Every Servarr service must be explicitly exposed through the HAProxy backend allowlist. Missing services: "
          + lib.concatStringsSep ", " unexposedServiceNames;
      }

      # qBittorrent requires an inbound swarm port. Keep that exception
      # explicit so it cannot disappear silently.
      {
        assertion = lib.elem 6881 config.networking.firewall.allowedTCPPorts;
        message = "qBittorrent swarm TCP port 6881 must remain explicitly allowed when Servarr is enabled.";
      }

      {
        assertion = lib.elem 6881 config.networking.firewall.allowedUDPPorts;
        message = "qBittorrent swarm UDP port 6881 must remain explicitly allowed when Servarr is enabled.";
      }
    ];
  };
}
