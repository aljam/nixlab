{
  lib,
  config,
  ...
}:
let
  cfg = config.modules.features.pawtunes;
  publicPort = 8091;
  containerPort = 8092;
  dataDir = "/var/lib/pawtunes";
in
{
  options.modules.features.pawtunes = {
    enable = lib.mkEnableOption "PawTunes web radio player";

    image = lib.mkOption {
      type = lib.types.str;
      default = "jackyprahec/pawtunes:latest";
      description = "PawTunes container image.";
    };
  };

  config = lib.mkIf cfg.enable {
    # The pfSense HAProxy gateway terminates public TLS and forwards to this
    # LAN-only backend. PawTunes itself remains bound to loopback.
    networking.proxyBackendPorts = [ publicPort ];

    virtualisation.oci-containers.containers.pawtunes = {
      image = cfg.image;
      autoStart = true;

      ports = [
        "127.0.0.1:${toString containerPort}:80"
      ];

      volumes = [
        "${dataDir}/config:/var/www/html/inc/config"
        "${dataDir}/locale:/var/www/html/inc/locale"
        "${dataDir}/data:/var/www/html/data"
      ];

      extraOptions = [
        "--restart=unless-stopped"
        "--pull=missing"
      ];
    };

    services.nginx.virtualHosts."pawtunes-backend" = {
      listen = [
        {
          addr = config.networking.servicesBindAddress;
          port = publicPort;
        }
        {
          addr = "127.0.0.1";
          port = publicPort;
        }
      ];

      locations."/" = {
        proxyPass = "http://127.0.0.1:${toString containerPort}";

        extraConfig = ''
          proxy_set_header Host $host;
          proxy_set_header X-Real-IP $remote_addr;
          proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
          proxy_set_header X-Forwarded-Proto $scheme;
        '';
      };
    };
  };
}
