{ ... }:
{
  name = "tailscale-health";

  nodes.machine =
    { ... }:
    {
      imports = [
        ../modules/features/tailscale-health.nix
        ../modules/features/systemd-hardening.nix
      ];

      services.tailscale.enable = true;
      modules.features.tailscale-health.enable = true;
      modules.features.node-exporter.enable = true;
      modules.features.systemd-hardening.enable = true;
    };

  testScript = ''
    start_all()

    with subtest("Tailscale health service is configured"):
        machine.succeed("systemctl cat nixlab-tailscale-health.service")
        machine.succeed("systemctl cat nixlab-tailscale-health.timer")

    with subtest("Tailscale health metrics are collected every minute"):
        machine.succeed(
            "systemctl cat nixlab-tailscale-health.timer | grep -q 'OnCalendar=.*:00'"
        )

    with subtest("Tailscale health service writes to the node-exporter textfile directory"):
        machine.succeed(
            "systemctl cat nixlab-tailscale-health.service | grep -q '/var/lib/node-exporter/textfile/tailscale.prom'"
        )

    with subtest("Tailscale health service runs and writes metrics"):
        machine.succeed("systemctl start nixlab-tailscale-health.service")
        machine.succeed("test -s /var/lib/node-exporter/textfile/tailscale.prom")

    with subtest("Tailscale metrics expose at least one tailscaled_ metric"):
        machine.succeed("grep -q '^tailscaled_' /var/lib/node-exporter/textfile/tailscale.prom")

    with subtest("Tailscale metric names for debugging"):
        machine.execute("grep '^tailscaled_' /var/lib/node-exporter/textfile/tailscale.prom")
  '';
}
