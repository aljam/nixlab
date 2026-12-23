{ config, lib, ... }:

let
  cfg = config.modules.features.reverse-proxy-backends;

  # Ports behind Kanidm forward auth are only reachable through its nginx.
  backendPorts = lib.subtractLists config.networking.ssoProtectedPorts config.networking.proxyBackendPorts;

  nodeExporter = config.services.prometheus.exporters.node;
  smartctlExporter = config.services.prometheus.exporters.smartctl;
  nutExporter = config.services.prometheus.exporters.nut;
  prometheusIP = config.networking.fleet.${config.networking.monitoringServer}.ip;

  haproxyRule = lib.concatMapStrings (port: ''
    ip saddr ${config.networking.fleet.proxy.ip} tcp dport ${toString port} accept comment "HAProxy backend"
  '') backendPorts;

  prometheusRule = lib.optionalString (nodeExporter.enable && prometheusIP != null) ''
    ip saddr ${prometheusIP} tcp dport ${toString nodeExporter.port} accept comment "Prometheus node exporter scrape"
  '';

  smartctlRule = lib.optionalString (smartctlExporter.enable && prometheusIP != null) ''
    ip saddr ${prometheusIP} tcp dport ${toString smartctlExporter.port} accept comment "Prometheus smartctl exporter scrape"
  '';

  nutRule = lib.optionalString (nutExporter.enable && prometheusIP != null) ''
    ip saddr ${prometheusIP} tcp dport ${toString nutExporter.port} accept comment "Prometheus NUT exporter scrape"
  '';
in
{
  options.modules.features.reverse-proxy-backends.enable =
    lib.mkEnableOption "HAProxy backend and Prometheus scrape firewall rules";

  config = lib.mkIf cfg.enable {
    networking.firewall.extraInputRules = lib.concatStrings [
      haproxyRule
      prometheusRule
      smartctlRule
      nutRule
    ];

    # The allowlist itself (forbidden ports, duplicates, bind address) is
    # validated in ./security-policy.nix.
  };
}
