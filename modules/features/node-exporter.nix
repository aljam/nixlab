{
  config,
  lib,
  options,
  ...
}:
let
  cfg = config.modules.features.node-exporter;
  # Real hosts declare servicesBindAddress in modules/roles/common.nix.
  # That address is fleet.<host>.ip: LAN on servers, Tailscale on navi/oryx.
  # Prometheus scrapes that same address. Tests that import this module
  # without the option keep the NixOS default listen address.
  bindAddress =
    if options.networking ? servicesBindAddress then config.networking.servicesBindAddress else null;
  listenPort = 9100;
in
{
  options.modules.features.node-exporter = {
    enable = lib.mkEnableOption "Prometheus node exporter";

    textfileDirectory = lib.mkOption {
      type = lib.types.path;
      default = "/var/lib/node-exporter/textfile";
      readOnly = true;
      description = ''
        Directory read by node_exporter's textfile collector. Units that publish
        their own metrics write `*.prom` files here.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    services.prometheus.exporters.node = {
      enable = true;
      port = listenPort;
      enabledCollectors = lib.mkForce [
        "systemd"
        "cpu"
        "diskstats"
        "filesystem"
        "netdev"
        "zfs"
        "hwmon"
        "nvme"
        "textfile"
      ];
      # Without a directory the textfile collector is enabled but reads nothing.
      extraFlags = [
        "--collector.textfile.directory=${cfg.textfileDirectory}"
      ]
      ++ lib.optional (
        bindAddress != null && bindAddress != "127.0.0.1"
      ) "--web.listen-address=127.0.0.1:${toString listenPort}";
    }
    // lib.optionalAttrs (bindAddress != null) {
      listenAddress = bindAddress;
    };

    # Owned here so that metric writers neither create the directory themselves
    # nor depend on another writer having run first.
    systemd.tmpfiles.rules = [
      "d ${cfg.textfileDirectory} 0750 node-exporter node-exporter - -"
    ];

    roles.security.systemdHardenedServices = [ "prometheus-node-exporter" ];

    # Keep host visibility for system, ZFS, filesystem, and hardware collectors.
    # The shared baseline defaults ProtectSystem to "strict"; node-exporter
    # requires broader host filesystem visibility, so disable that specific
    # restriction while retaining the rest of the baseline.
    systemd.services.prometheus-node-exporter.serviceConfig = {
      ProtectSystem = "no";

      # Node exporter requires host-wide /proc visibility for CPU, memory,
      # load, file-descriptor, networking, and entropy metrics.
      ProtectProc = "no";
      ProcSubset = "all";
    };
  };
}
