{ lib, ... }:
{
  name = "host-baseline";

  nodes.machine =
    { ... }:
    {
      imports = [
        ../modules/features/host-baseline.nix
        ../modules/features/node-exporter.nix
        # Declares roles.security.systemdHardenedServices, which node-exporter sets.
        ../modules/features/systemd-hardening.nix
      ];

      modules.features.host-baseline.enable = true;
      modules.features.node-exporter.enable = true;
      modules.features.systemd-hardening.enable = true;

      services.openssh = {
        enable = true;
        settings = {
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
          PermitRootLogin = "no";
        };
      };
    };

  testScript = ''
    textfile = "/var/lib/node-exporter/textfile/nixlab-host-baseline.prom"

    machine.start()
    machine.wait_for_unit("multi-user.target")

    # The timer first fires two minutes after boot; run the oneshot now.
    machine.succeed("systemctl start nixlab-host-baseline.service")
    machine.wait_for_file(textfile)

    with subtest("SSH hardening remains healthy"):
        machine.succeed(f"grep -q 'nixlab_host_baseline_ssh_hardening_ok 1' {textfile}")

    with subtest("baseline metrics are exported"):
        machine.succeed(f"grep -q 'nixlab_host_baseline_failed_system_units' {textfile}")
        machine.succeed(f"grep -q 'nixlab_host_baseline_journal_usage_bytes' {textfile}")

    with subtest("node exporter serves the baseline metrics"):
        machine.wait_for_unit("prometheus-node-exporter.service")
        machine.wait_for_open_port(9100)
        # Capture first: `grep -q` closes the pipe early and makes curl exit 23.
        metrics = machine.succeed("curl -fsS http://127.0.0.1:9100/metrics")
        assert "nixlab_host_baseline_ssh_hardening_ok 1" in metrics, "baseline metric missing from node exporter"
  '';
}
