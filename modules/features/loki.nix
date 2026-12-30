{
  config,
  lib,
  ...
}:
let
  # Log shippers and the proxy. Desktops use Tailscale for `ip` and a
  # separate LAN address for `lanIp`. The proxy stays because desktop
  # journals may arrive through it. The NAS does not ship logs.
  lokiClientNames = [
    "navi"
    "oryx"
    "r820"
    "r730"
    "r730xd"
    "proxy"
  ];
  lokiSources = lib.unique (
    lib.concatMap (
      name:
      let
        host = config.networking.fleet.${name};
      in
      lib.optionals ((host.ip or null) != null) [ host.ip ]
      ++ lib.optionals ((host.lanIp or null) != null) [ host.lanIp ]
    ) lokiClientNames
  );
in
{
  options.services.nixlab.loki = {
    enable = lib.mkEnableOption "Loki log aggregation server";

    listenAddress = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Address on which Loki listens for Alloy and Grafana clients.";
    };

    retentionPeriod = lib.mkOption {
      type = lib.types.str;
      default = "720h";
      description = "How long Loki retains log data. The default is 30 days.";
    };
  };

  config = lib.mkIf config.services.nixlab.loki.enable {
    roles.security.systemdHardenedServices = [ "loki" ];

    services.loki = {
      enable = true;

      configuration = {
        server = {
          http_listen_address = config.services.nixlab.loki.listenAddress;
          http_listen_port = 3100;
          # Only Loki itself uses gRPC here (single process).
          grpc_listen_address = "127.0.0.1";
          grpc_listen_port = 9096;
        };

        # Tenant header only; this is not cryptographic authentication.
        # Alloy and Grafana send X-Scope-OrgID: nixlab. The LAN bind and
        # fleet-source firewall remain the access control.
        auth_enabled = true;

        common = {
          # Loki calls itself back over gRPC on this address. It must match
          # grpc_listen_address, or queries hang.
          instance_addr = "127.0.0.1";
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

    networking.firewall.extraInputRules =
      lib.mkIf (config.services.nixlab.loki.listenAddress != "127.0.0.1")
        ''
          ip saddr { ${lib.concatStringsSep ", " lokiSources} } tcp dport 3100 accept comment "Loki from fleet hosts"
        '';

    assertions = lib.optional (config.services.nixlab.loki.listenAddress != "127.0.0.1") {
      assertion = lokiSources != [ ];
      message = "Loki needs at least one fleet address when it listens on a non-loopback address.";
    };
  };
}
