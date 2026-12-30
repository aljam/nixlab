# Uptime Kuma status dashboard on r730xd.
#
# Monitoring/admin UI, same exposure model as Homepage: the module lists
# the app port in proxyBackendPorts, sso-forward-auth puts it on
# ssoProtectedPorts, and the process listens on loopback so HAProxy
# reaches it only through the Kanidm nginx on 8090.
#
# Uptime Kuma 2.5 has no OIDC, Remote-User, or DISABLE_AUTH env var.
# disableAuth and trustProxy live in SQLite. A oneshot waits until the
# schema exists, stops the daemon, reconciles those settings and the
# Homepage monitors, then starts it again. Managed rows use description
# nixlab:<id> so a redeploy updates them and leaves UI-added monitors
# alone. kuma.db is never written while the daemon is running.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.features.uptime-kuma;
  port = 3001;
  domain = config.networking.myDomain;
  ssoHosts = lib.attrNames (config.modules.features.sso-forward-auth.upstreams or { });
  dbPath = "/var/lib/uptime-kuma/kuma.db";
  stateDir = "/var/lib/private/uptime-kuma";

  mkMonitor =
    {
      id,
      name,
      url,
      group,
      weight,
      sso ? false,
      acceptedStatusCodes ? [ "200-399" ],
    }:
    {
      inherit
        id
        name
        url
        group
        weight
        acceptedStatusCodes
        ;
      maxRedirects = if sso then 0 else 10;
    };

  hostUrl = host: "https://${host}.${domain}";

  desired = {
    settings = {
      disableAuth = true;
      trustProxy = true;
    };
    groups = [
      {
        id = "general";
        name = "General";
        weight = 1000;
      }
      {
        id = "media";
        name = "Media & Requests";
        weight = 2000;
      }
      {
        id = "downloads";
        name = "Downloads";
        weight = 3000;
      }
      {
        id = "identity";
        name = "Identity / communication";
        weight = 4000;
      }
      {
        id = "monitoring";
        name = "Monitoring";
        weight = 5000;
      }
    ];
    monitors = [
      (mkMonitor {
        id = "derezzed";
        name = "Derezzed";
        url = "https://${domain}";
        group = "general";
        weight = 1010;
      })
      (mkMonitor {
        id = "urbit";
        name = "Urbit";
        url = hostUrl "urbit";
        group = "general";
        weight = 1020;
      })
      (mkMonitor {
        id = "git";
        name = "Forgejo";
        url = hostUrl "git";
        group = "general";
        weight = 1030;
      })
      (mkMonitor {
        id = "search";
        name = "SearXNG";
        url = hostUrl "search";
        group = "general";
        weight = 1040;
        acceptedStatusCodes = [
          "200-399"
          "429"
        ];
      })
      (mkMonitor {
        id = "paperless";
        name = "Paperless";
        url = hostUrl "paperless";
        group = "general";
        weight = 1050;
        sso = lib.elem "paperless" ssoHosts;
      })
      (mkMonitor {
        id = "miniflux";
        name = "Miniflux";
        url = hostUrl "miniflux";
        group = "general";
        weight = 1060;
        sso = lib.elem "miniflux" ssoHosts;
      })
      (mkMonitor {
        id = "bookmarks";
        name = "Linkding";
        url = hostUrl "bookmarks";
        group = "general";
        weight = 1070;
        sso = lib.elem "bookmarks" ssoHosts;
      })
      (mkMonitor {
        id = "jellyfin";
        name = "Jellyfin";
        url = hostUrl "jellyfin";
        group = "media";
        weight = 2010;
      })
      (mkMonitor {
        id = "seerr";
        name = "Seerr";
        url = hostUrl "seerr";
        group = "media";
        weight = 2020;
      })
      (mkMonitor {
        id = "peertube";
        name = "PeerTube";
        url = hostUrl "peertube";
        group = "media";
        weight = 2030;
      })
      (mkMonitor {
        id = "radio";
        name = "Radio";
        url = hostUrl "radio";
        group = "media";
        weight = 2040;
      })
      (mkMonitor {
        id = "photos";
        name = "Immich";
        url = hostUrl "photos";
        group = "media";
        weight = 2050;
      })
      (mkMonitor {
        id = "sonarr";
        name = "Sonarr";
        url = hostUrl "sonarr";
        group = "downloads";
        weight = 3010;
        sso = lib.elem "sonarr" ssoHosts;
      })
      (mkMonitor {
        id = "radarr";
        name = "Radarr";
        url = hostUrl "radarr";
        group = "downloads";
        weight = 3020;
        sso = lib.elem "radarr" ssoHosts;
      })
      (mkMonitor {
        id = "prowlarr";
        name = "Prowlarr";
        url = hostUrl "prowlarr";
        group = "downloads";
        weight = 3030;
        sso = lib.elem "prowlarr" ssoHosts;
      })
      (mkMonitor {
        id = "bazarr";
        name = "Bazarr";
        url = hostUrl "bazarr";
        group = "downloads";
        weight = 3040;
        sso = lib.elem "bazarr" ssoHosts;
      })
      (mkMonitor {
        id = "lidarr";
        name = "Lidarr";
        url = hostUrl "lidarr";
        group = "downloads";
        weight = 3050;
        sso = lib.elem "lidarr" ssoHosts;
      })
      (mkMonitor {
        id = "autobrr";
        name = "Autobrr";
        url = hostUrl "autobrr";
        group = "downloads";
        weight = 3060;
        sso = lib.elem "autobrr" ssoHosts;
      })
      (mkMonitor {
        id = "qb";
        name = "qBittorrent";
        url = hostUrl "qb";
        group = "downloads";
        weight = 3070;
        sso = lib.elem "qb" ssoHosts;
      })
      (mkMonitor {
        id = "vault";
        name = "Vaultwarden";
        url = hostUrl "vault";
        group = "identity";
        weight = 4010;
      })
      (mkMonitor {
        id = "matrix";
        name = "Matrix";
        url = hostUrl "matrix";
        group = "identity";
        weight = 4020;
      })
      (mkMonitor {
        id = "rtc";
        name = "Matrix RTC";
        url = hostUrl "rtc";
        group = "identity";
        weight = 4030;
      })
      (mkMonitor {
        id = "auth";
        name = "Kanidm";
        url = "https://auth.${domain}/status";
        group = "identity";
        weight = 4040;
        acceptedStatusCodes = [ "200-299" ];
      })
      (mkMonitor {
        id = "grafana";
        name = "Grafana";
        url = hostUrl "grafana";
        group = "monitoring";
        weight = 5010;
      })
      (mkMonitor {
        id = "status";
        name = "Uptime Kuma";
        url = hostUrl "status";
        group = "monitoring";
        weight = 5020;
        sso = lib.elem "status" ssoHosts;
      })
      (mkMonitor {
        id = "home";
        name = "Homepage";
        url = hostUrl "home";
        group = "monitoring";
        weight = 5030;
        sso = lib.elem "home" ssoHosts;
      })
    ];
  };

  desiredFile = pkgs.writeText "uptime-kuma-desired.json" (builtins.toJSON desired);

  pythonEnv = pkgs.python3.withPackages (ps: [ ps.bcrypt ]);

  provision = pkgs.writeShellApplication {
    name = "uptime-kuma-provision";
    runtimeInputs = [
      pythonEnv
      pkgs.coreutils
      pkgs.curl
      pkgs.systemd
    ];
    text = ''
      db=${lib.escapeShellArg dbPath}
      state=${lib.escapeShellArg stateDir}
      desired=${desiredFile}
      py=${./uptime-kuma-provision.py}

      wait_ready() {
        local attempt=0
        while [ "$attempt" -lt 90 ]; do
          attempt=$((attempt + 1))
          if curl -sf -o /dev/null "http://127.0.0.1:${toString port}/" && [ -f "$db" ]; then
            return 0
          fi
          sleep 1
        done
        echo "uptime-kuma did not become ready on 127.0.0.1:${toString port}" >&2
        return 1
      }

      restore_owner() {
        local owner
        owner=$(stat -c '%u:%g' "$state")
        chown "$owner" "$state"/kuma.db "$state"/kuma.db-wal "$state"/kuma.db-shm 2>/dev/null || true
        chmod 0640 "$state"/kuma.db 2>/dev/null || true
      }

      wait_ready

      if python3 "$py" --db "$db" --desired "$desired" --check; then
        exit 0
      fi

      systemctl stop uptime-kuma.service
      trap 'restore_owner; systemctl start uptime-kuma.service' EXIT
      hash=$(python3 -c 'import bcrypt, secrets; print(bcrypt.hashpw(secrets.token_bytes(32), bcrypt.gensalt(rounds=10)).decode())')
      hash_file=$(mktemp)
      printf '%s' "$hash" > "$hash_file"
      python3 "$py" --db "$db" --desired "$desired" --password-hash-file "$hash_file" --apply
      rm -f "$hash_file"
      restore_owner
      systemctl start uptime-kuma.service
      trap - EXIT
      wait_ready
    '';
  };
in
{
  options.modules.features.uptime-kuma.enable = lib.mkEnableOption "Uptime Kuma status dashboard";

  config = lib.mkIf cfg.enable {
    networking.proxyBackendPorts = [ port ];

    roles.security.systemdHardenedServices = [ "uptime-kuma" ];

    services.uptime-kuma = {
      enable = true;
      settings = {
        HOST = "127.0.0.1";
        PORT = toString port;
      };
    };

    systemd.services.uptime-kuma-provision = {
      description = "Seed Uptime Kuma disableAuth and Homepage monitors";
      after = [
        "uptime-kuma.service"
        "network-online.target"
      ];
      wants = [ "network-online.target" ];
      wantedBy = [
        "multi-user.target"
        "uptime-kuma.service"
      ];
      restartTriggers = [ desiredFile ];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = lib.getExe provision;
        TimeoutStartSec = "5min";
      };
    };

    assertions = [
      {
        assertion = config.services.uptime-kuma.settings.HOST == "127.0.0.1";
        message = "Uptime Kuma must listen on loopback so only the Kanidm forward-auth nginx can reach it.";
      }
      {
        assertion = config.modules.features.sso-forward-auth.enable or false;
        message = "modules.features.uptime-kuma requires modules.features.sso-forward-auth.";
      }
      {
        assertion = (config.modules.features.sso-forward-auth.upstreams.status or null) == port;
        message = "modules.features.sso-forward-auth.upstreams.status must be ${toString port}.";
      }
    ];
  };
}
