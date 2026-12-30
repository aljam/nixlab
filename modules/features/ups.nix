# UPS monitoring and clean shutdown with NUT (Network UPS Tools).
#
# One APC Smart-UPS (rack, USB) protects the servers. It is plugged into one
# host, the primary (r820), which runs the NUT driver and upsd. The other
# servers are secondaries: upsmon only, watching the UPS over the LAN.
#
# Shutdown sequence (NUT's standard primary/secondary behaviour):
#   1. The UPS is on battery and the driver reports it low (see lowBattery).
#   2. upsd on the primary sets the forced-shutdown (FSD) flag.
#   3. The secondaries see FSD, log out of upsd and shut down right away.
#   4. The primary waits up to HOSTSYNC (15 s) for them to log out, then
#      shuts itself down last and writes /run/killpower.
#   5. At the very end of the primary's shutdown, ups-killpower tells the UPS
#      to cut its outlets after offdelay and to switch them back on ondelay
#      seconds after mains returns, so every server boots again by itself
#      (the BIOS must be set to power on after AC loss).
#
# Credentials: two upsd users, so a secondary cannot act as the primary.
# Both passwords live in secrets/ups.yaml and are handed to NUT as systemd
# credentials (never in the Nix store or argv).
#
# Exposure: upsd listens on loopback and the primary's LAN address only, and
# the firewall admits port 3493 from the listed secondaries only. The
# Prometheus NUT exporter binds the LAN address and is scraped by the
# monitoring server only (reverse-proxy-backends.nix).
{
  lib,
  config,
  mkSecret,
  ...
}:
let
  cfg = config.modules.features.ups;
  fleet = config.networking.fleet;

  isPrimary = cfg.role == "primary";
  serverIp = fleet.${cfg.serverHost}.ip;

  upsName = "ups";
  port = 3493;

  primarySecret = "ups-primary-password";
  secondarySecret = "ups-secondary-password";

  # Time the UPS waits after the kill-power command before it cuts its
  # outlets. Secondaries only start shutting down about HOSTSYNC (15 s) before
  # the primary, so this has to cover the slowest secondary, which is r730xd
  # (ZFS export, PostgreSQL clients). The unit default is 20 s.
  offDelay = 120;
  # Delay before the outlets come back once mains returns. Must exceed offDelay.
  onDelay = 300;
in
{
  options.modules.features.ups = {
    enable = lib.mkEnableOption "NUT monitoring of the rack UPS and clean shutdown on power loss";

    role = lib.mkOption {
      type = lib.types.enum [
        "primary"
        "secondary"
      ];
      default = "secondary";
      description = ''
        primary: the host the UPS is plugged into by USB. It runs the driver,
        upsd, upsmon and the Prometheus exporter, and shuts down last.
        secondary: upsmon only. It shuts down as soon as the primary signals
        a forced shutdown.
      '';
    };

    serverHost = lib.mkOption {
      type = lib.types.str;
      default = "r820";
      description = "Fleet host that has the UPS attached and runs upsd. Its fleet address is where upsd listens.";
    };

    clients = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "r730"
        "r730xd"
      ];
      description = "Fleet hosts that may connect to upsd (port 3493). Only used on the primary.";
    };

    vendorId = lib.mkOption {
      type = lib.types.str;
      default = "051d";
      description = "USB vendor ID of the UPS (051d is American Power Conversion). Keeps the driver from binding to another HID device.";
    };

    productId = lib.mkOption {
      type = lib.types.str;
      default = "0003";
      description = "USB product ID of the UPS (`lsusb` shows 051d:0003 for the Smart-UPS on r820).";
    };

    lowBattery = {
      runtimeSeconds = lib.mkOption {
        type = lib.types.ints.positive;
        default = 300;
        description = ''
          The UPS counts as low once its estimated runtime drops below this.
          Five minutes is far more than the servers need to stop, and leaves a
          margin because the runtime estimate falls quickly under load. The
          UPS's own low-battery flag is ignored (ignorelb) because it only
          allows a couple of minutes.
        '';
      };

      chargePercent = lib.mkOption {
        type = lib.types.ints.between 1 99;
        default = 30;
        description = "The UPS also counts as low when the battery charge drops below this percentage.";
      };
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        assertions = [
          {
            assertion = isPrimary == (config.networking.hostName == cfg.serverHost);
            message = "modules.features.ups: the primary must be the host named in serverHost (${cfg.serverHost}), and no other host may be the primary.";
          }
        ];

        sops.secrets = lib.genAttrs ([ secondarySecret ] ++ lib.optional isPrimary primarySecret) (
          name:
          mkSecret {
            inherit name;
            sopsFile = ../../secrets/ups.yaml;
            owner = "nutmon";
            group = "nutmon";
            restartUnits = [ "upsmon.service" ] ++ lib.optional isPrimary "upsd.service";
          }
        );

        power.ups = {
          enable = true;
          mode = if isPrimary then "netserver" else "netclient";
          upsmon.monitor.${upsName} =
            if isPrimary then
              {
                system = "${upsName}@127.0.0.1";
                user = "upsmon-primary";
                passwordFile = config.sops.secrets.${primarySecret}.path;
                type = "primary";
              }
            else
              {
                system = "${upsName}@${serverIp}";
                user = "upsmon-secondary";
                passwordFile = config.sops.secrets.${secondarySecret}.path;
                type = "secondary";
              };
        };
      }

      (lib.mkIf isPrimary {
        power.ups = {
          ups.${upsName} = {
            driver = "usbhid-ups";
            port = "auto";
            description = "APC Smart-UPS 2200 rack";
            directives = [
              "vendorid = ${cfg.vendorId}"
              "productid = ${cfg.productId}"
              "ignorelb"
              "override.battery.charge.low = ${toString cfg.lowBattery.chargePercent}"
              "override.battery.runtime.low = ${toString cfg.lowBattery.runtimeSeconds}"
              "offdelay = ${toString offDelay}"
              "ondelay = ${toString onDelay}"
            ];
          };

          # Loopback for the local upsmon, upsc and the exporter; the LAN
          # address for the secondaries. Never 0.0.0.0.
          upsd.listen = [
            {
              address = "127.0.0.1";
              inherit port;
            }
            {
              address = serverIp;
              inherit port;
            }
          ];

          users = {
            upsmon-primary = {
              passwordFile = config.sops.secrets.${primarySecret}.path;
              upsmon = "primary";
            };
            upsmon-secondary = {
              passwordFile = config.sops.secrets.${secondarySecret}.path;
              upsmon = "secondary";
            };
          };
        };

        networking.firewall.extraInputRules = lib.concatMapStrings (host: ''
          ip saddr ${fleet.${host}.ip} tcp dport ${toString port} accept comment "NUT upsd from ${host}"
        '') cfg.clients;

        # Reads are unauthenticated in NUT, which is all the exporter needs.
        services.prometheus.exporters.nut = {
          enable = true;
          listenAddress = serverIp;
          nutServer = "127.0.0.1";
        };

        # upsd is the only NUT process that takes network connections, so it
        # gets the shared baseline. upsmon (it runs the shutdown) and the
        # driver (it needs the USB device) are left alone on purpose.
        roles.security.systemdHardenedServices = [ "upsd" ];

        # "strict" would make /run read-only, but upsd's ExecStartPre writes
        # its credentials file to /run/nut.
        systemd.services.upsd.serviceConfig.ProtectSystem = "full";
      })
    ]
  );
}
