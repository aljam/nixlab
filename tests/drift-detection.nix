{ lib, ... }:
{
  name = "drift-detection";

  nodes.machine =
    { ... }:
    {
      imports = [
        ../modules/features/drift-monitoring.nix
        ../modules/features/systemd-hardening.nix
        ../modules/features/node-exporter.nix
      ];

      modules.features.node-exporter.enable = true;
      modules.features.systemd-hardening.enable = true;

      modules.features.drift-monitoring = {
        enable = true;
        expectedRevision = "expected-revision";
        revisionCommand = "echo actual-revision";
        criticalUnits = [ "sshd.service" ];
        allowedTcpPorts = [ 22 ];
        allowedUdpPorts = [ ];
      };

      services.openssh.enable = true;
    };

  testScript = ''
    machine.wait_for_unit("nixlab-drift-metrics.timer")

    machine.succeed("systemctl start nixlab-drift-metrics.service")
    machine.wait_for_file("/var/lib/node-exporter/textfile/nixlab-drift.prom")

    machine.succeed(
      "grep -q 'nixlab_drift_revision_mismatch 1' /var/lib/node-exporter/textfile/nixlab-drift.prom"
    )

    machine.succeed("systemctl stop sshd.service")
    machine.succeed("systemctl start nixlab-drift-metrics.service")

    machine.succeed(
      "grep -q 'nixlab_drift_failed_critical_units 1' /var/lib/node-exporter/textfile/nixlab-drift.prom"
    )

    machine.succeed("systemctl start sshd.service")
  '';
}
