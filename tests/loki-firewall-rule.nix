# Regression check for the Loki source firewall rule.
#
# This is a pure evaluation check: it reads the rules that each host's
# configuration actually renders into `networking.firewall.extraInputRules`, so
# it needs no VM and finishes in seconds. It complements
# tests/nftables-input-rules.nix, which checks that every rule is well formed
# and that Loki has *a* rule, but does not look at what the Loki rule allows.
#
# For every host that runs Loki on a non-loopback address it requires that:
#
#   1. each input rule for TCP/3100 has the exact shape
#      `ip saddr <sources> tcp dport 3100 accept [comment "..."]`;
#   2. every source is an exact address declared in `networking.fleet` (`ip`
#      or `lanIp`), so broad CIDRs and unknown hosts fail;
#   3. TCP/3100 is not opened through `allowedTCPPorts`, `allowedTCPPortRanges`
#      or `allowedUDPPorts`;
#   4. Loki's internal gRPC port (TCP/9096) is not opened at all.
#
# `sources` may be a single address or an nftables set such as
# `{ 192.168.1.1, 192.168.1.3 }`, so the rule can be narrowed without changing
# this check.
{ pkgs, hosts }:

let
  inherit (pkgs) lib;

  lokiPort = 3100;
  grpcPort = 9096;

  isBlank = line: builtins.match "[[:space:]]*" line != null;

  rulesOf =
    cfg: lib.filter (l: !(isBlank l)) (lib.splitString "\n" cfg.networking.firewall.extraInputRules);

  # Does the rule mention this port as a standalone number?
  mentions = port: line: builtins.match ".*[^0-9]${toString port}([^0-9].*|)" line != null;

  # Returns [ "<sources>" ] for `ip saddr <sources> tcp dport 3100 accept ...`.
  parseLokiRule =
    line:
    builtins.match "[[:space:]]*ip[[:space:]]+saddr[[:space:]]+(.*[^[:space:]])[[:space:]]+tcp[[:space:]]+dport[[:space:]]+${toString lokiPort}[[:space:]]+accept([[:space:]]+comment[[:space:]]+\"[^\"]*\")?[[:space:]]*" line;

  sourcesOf =
    spec:
    lib.filter (s: s != "") (
      lib.splitString " " (
        builtins.replaceStrings
          [
            "{"
            "}"
            ","
            "\t"
          ]
          [
            " "
            " "
            " "
            " "
          ]
          spec
      )
    );

  fleetAddresses =
    cfg:
    lib.concatMap (
      host:
      lib.optionals ((host.ip or null) != null) [ host.ip ]
      ++ lib.optionals ((host.lanIp or null) != null) [ host.lanIp ]
    ) (lib.attrValues cfg.networking.fleet);

  isFleetAddress = cfg: source: lib.elem source (fleetAddresses cfg);

  tcpOpen =
    cfg: port:
    lib.elem port cfg.networking.firewall.allowedTCPPorts
    || lib.any (r: r.from <= port && port <= r.to) cfg.networking.firewall.allowedTCPPortRanges;

  udpOpen = cfg: port: lib.elem port cfg.networking.firewall.allowedUDPPorts;

  checkHost =
    name: node:
    let
      cfg = node.config;
      fail = msg: "${name}: ${msg}";
      rules = rulesOf cfg;
      lokiRules = lib.filter (mentions lokiPort) rules;
      sourcesFor = line: sourcesOf (builtins.head (parseLokiRule line));
      malformed = lib.filter (l: parseLokiRule l == null) lokiRules;
      wellFormed = lib.filter (l: parseLokiRule l != null) lokiRules;
    in
    # 1. Only the exact `ip saddr … tcp dport 3100 accept` shape is allowed.
    map (
      l: fail "Loki input rule is not `ip saddr <sources> tcp dport ${toString lokiPort} accept`: ${l}"
    ) malformed
    # 2. Every source is an exact fleet address, never a broad CIDR.
    ++ lib.concatMap (
      l:
      map (s: fail "Loki input rule source `${s}` is not an address in networking.fleet: ${l}") (
        lib.filter (s: !(isFleetAddress cfg s)) (sourcesFor l)
      )
    ) wellFormed
    # 3. TCP/3100 is only reachable through the source-scoped rule.
    ++ lib.optional (tcpOpen cfg lokiPort) (
      fail "Loki port ${toString lokiPort} is opened through allowedTCPPorts or allowedTCPPortRanges"
    )
    ++ lib.optional (udpOpen cfg lokiPort) (fail "Loki port ${toString lokiPort} is opened for UDP")
    # 4. The internal gRPC port is never exposed.
    ++ lib.optional (tcpOpen cfg grpcPort || lib.any (mentions grpcPort) rules) (
      fail "Loki gRPC port ${toString grpcPort} must not be reachable from the network"
    );

  lokiHosts = lib.filterAttrs (
    _: node:
    (node.config.services.nixlab.loki.enable or false)
    && node.config.services.nixlab.loki.listenAddress != "127.0.0.1"
  ) hosts;

  failures = lib.concatLists (lib.mapAttrsToList checkHost lokiHosts);

  report = lib.concatStrings (
    lib.mapAttrsToList (name: node: ''
      # ${name}
      ${lib.concatStringsSep "\n" (lib.filter (mentions lokiPort) (rulesOf node.config))}
    '') lokiHosts
  );
in
if failures == [ ] then
  pkgs.writeText "loki-firewall-rule-ok" report
else
  throw ''
    Loki firewall rule check failed:
    ${lib.concatMapStringsSep "\n" (f: "  - ${f}") failures}
  '';
