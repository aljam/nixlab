{
  config,
  lib,
  pkgs,
  ...
}:
let
  allowedHosts =
    if config.services.nixlab.loki.allowedHosts == [ ] then
      builtins.attrNames config.networking.fleet
    else
      config.services.nixlab.loki.allowedHosts;

  allowedRules = lib.concatMapStringsSep "\n" (
    host:
    let
      ip = config.networking.fleet.${host}.ip or null;
    in
    lib.optionalString (ip != null) ''
      ip saddr ${ip} tcp dport 3100 accept comment "Loki from ${host}"
    ''
  ) allowedHosts;

  unknownHosts = lib.filter (host: !(config.networking.fleet ? ${host})) allowedHosts;
in
{
  options.services.nixlab.loki = {
    enable = lib.mkEnableOption "Loki log aggregation server";

    listenAddress = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Address on which Loki listens for Alloy and Grafana clients.";
    };

    allowedHosts = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Fleet host names permitted to connect to Loki. An empty list permits every host declared in networking.fleet.";
    };

    retentionPeriod = lib.mkOption {
      type = lib.types.str;
      default = "720h";
      description = "How long Loki retains log data. The default is 30 days.";
    };
  };

  config = lib.mkIf config.services.nixlab.loki.enable {
    assertions = [
      {
        assertion = unknownHosts == [ ];
        message = "services.nixlab.loki.allowedHosts contains hosts that are not declared in networking.fleet: ${lib.concatStringsSep ", " unknownHosts}";
      }
    ];

    roles.security.systemdHardenedServices = [ "loki" ];

    services.loki = {
      enable = true;

      configuration = {
        server = {
          http_listen_address = config.services.nixlab.loki.listenAddress;
          http_listen_port = 3100;
          grpc_listen_port = 9096;
        };

        auth_enabled = false;

        common = {
          replication_factor = 1;

          ring = {
            instance_addr = "127.0.0.1";
            kvstore.store = "inmemory";
          };
        };

        ingester = {
          lifecycler.address = "127.0.0.1";
          chunk_idle_period = "1h";
          chunk_retain_period = "30s";
          wal.enabled = true;
        };

        compactor = {
          working_directory = "/var/lib/loki/compactor";
          retention_enabled = true;
          delete_request_store = "filesystem";
        };

        schema_config.configs = [
          {
            from = "2024-01-01";
            store = "tsdb";
            object_store = "filesystem";
            schema = "v13";
            index = {
              prefix = "index_";
              period = "24h";
            };
          }
        ];

        storage_config = {
          filesystem.directory = "/var/lib/loki/chunks";

          tsdb_shipper = {
            active_index_directory = "/var/lib/loki/tsdb-index";
            cache_location = "/var/lib/loki/tsdb-cache";
          };
        };

        limits_config = {
          reject_old_samples = true;
          reject_old_samples_max_age = "168h";
          retention_period = config.services.nixlab.loki.retentionPeriod;
        };
      };
    };

    systemd.services.loki.serviceConfig = {
      ReadWritePaths = [ "/var/lib/loki" ];
    };

    networking.firewall.extraInputRules = lib.mkIf (
      config.services.nixlab.loki.listenAddress != "127.0.0.1"
    ) allowedRules;
  };
}
