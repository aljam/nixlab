# Public-service recovery-readiness drill.
#
# Validates that the repository retains the controls needed to recover a
# public-facing service: an intentional HTTPS endpoint inventory and a
# recovery matrix covering DNS, TLS, reverse proxy, public endpoints,
# upstream services, authentication, monitoring, and recovery sequencing.
#
# This is a static recovery-readiness check. It does not query production
# endpoints or modify production DNS, TLS, firewall, reverse-proxy, or
# service configuration.
{
  pkgs ? import <nixpkgs> { },
}:

let
  inherit (pkgs) lib;

  inventoryFailures = (import ./lib/public-endpoints.nix { inherit lib; }).failures;

  recoveryMatrix = builtins.readFile ../docs/runbooks/public-service-recovery-matrix.md;

  requiredRecoveryTopics = [
    "DNS recovery"
    "TLS recovery"
    "Reverse-proxy recovery"
    "Public-endpoint recovery"
    "Upstream-service recovery"
    "Authentication recovery"
    "Monitoring recovery"
    "Recovery sequence"
    "Pass criteria"
  ];

  missingRecoveryTopics = lib.filter (
    topic: !(lib.hasInfix topic recoveryMatrix)
  ) requiredRecoveryTopics;

  requiredRecoveryLinks = [
    "docs/PUBLIC_SERVICES.md"
    "docs/public-endpoints.json"
    "docs/NETWORKING.md"
    "docs/audits/certificate-tls-lifecycle.md"
    "docs/audits/dns-domain-management.md"
    "docs/audits/network-exposure-firewall.md"
    "docs/audits/monitoring-alerting.md"
    "docs/runbooks/incident-severity.md"
    "docs/runbooks/incident-evidence.md"
  ];

  missingRecoveryLinks = lib.filter (link: !(lib.hasInfix link recoveryMatrix)) requiredRecoveryLinks;

  failures =
    inventoryFailures
    ++ map (
      topic: "Public-service recovery matrix is missing recovery topic: ${topic}"
    ) missingRecoveryTopics
    ++ map (
      link: "Public-service recovery matrix is missing required link: ${link}"
    ) missingRecoveryLinks;

  failureReport = pkgs.writeText "public-service-recovery-drill-failures" (
    lib.concatStringsSep "\n" failures
  );
in
pkgs.runCommand "public-service-recovery-drill"
  {
    inherit failureReport;
  }
  ''
    if [ -s "$failureReport" ]; then
      echo "Public-service recovery-readiness checks failed:" >&2
      cat "$failureReport" >&2
      exit 1
    fi

    touch "$out"
  ''
