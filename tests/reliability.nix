# Static check for modules/features/reliability.nix:
# - systemd-oomd manages the root, system and user slices on every host.
# - zram swap is on everywhere, capped on the servers.
# - critical services are exempt from oomd and unlikely kernel-OOM victims.
# - the LLM servers on r730 are preferred kernel-OOM victims.
# - the hardware watchdog is on for the three servers (BMC driver) and off
#   for the desktops.
{ lib, hosts }:
let
  check = condition: message: if condition then true else throw message;
  servers = [
    "r820"
    "r730"
    "r730xd"
  ];
  desktops = [
    "navi"
    "oryx"
  ];

  svc = host: name: hosts.${host}.config.systemd.services.${name}.serviceConfig or { };
  isProtected =
    host: name:
    (svc host name).ManagedOOMPreference or null == "omit"
    && (svc host name).OOMScoreAdjust or null == -900;

  expectedProtected = {
    r820 = [
      "sshd"
      "nix-daemon"
      "postgresql"
      "upsmon"
      "upsd"
      "upsdrv"
    ];
    r730 = [
      "sshd"
      "nix-daemon"
      "upsmon"
    ];
    r730xd = [
      "sshd"
      "nix-daemon"
      "matrix-synapse"
      "vaultwarden"
      "prometheus"
      "alertmanager"
      "upsmon"
    ];
    navi = [
      "sshd"
      "nix-daemon"
      "tailscaled"
    ];
    oryx = [
      "sshd"
      "nix-daemon"
      "tailscaled"
    ];
  };

  hostChecks = lib.concatMap (
    host:
    let
      c = hosts.${host}.config;
      manager = c.systemd.settings.Manager;
      server = lib.elem host servers;
    in
    [
      (check (
        c.systemd.oomd.enable
        && c.systemd.oomd.enableRootSlice
        && c.systemd.oomd.enableSystemSlice
        && c.systemd.oomd.enableUserSlices
      ) "${host}: systemd-oomd must manage the root, system and user slices")
      (check c.zramSwap.enable "${host}: zram swap must be enabled")
      (check (
        server -> (c.zramSwap.memoryMax != null && c.zramSwap.memoryPercent <= 25)
      ) "${host}: server zram must stay modest and capped")
    ]
    ++ map (
      name:
      check (isProtected host name) "${host}: ${name} must be protected from oomd and the kernel OOM killer"
    ) expectedProtected.${host}
    ++ (
      if server then
        [
          (check (
            manager.RuntimeWatchdogSec or null == "30s"
          ) "${host}: hardware watchdog RuntimeWatchdogSec must be 30s")
          (check (
            manager.RebootWatchdogSec or null == "10min"
          ) "${host}: RebootWatchdogSec must be 10min so slow ZFS/PostgreSQL shutdowns are not reset")
          (check (lib.elem "ipmi_watchdog" c.boot.kernelModules) "${host}: the BMC watchdog driver ipmi_watchdog must be loaded")
          (check (lib.elem "iTCO_wdt" c.boot.blacklistedKernelModules) "${host}: iTCO_wdt must be blacklisted so it cannot take /dev/watchdog")
        ]
      else
        [
          (check (!(manager ? RuntimeWatchdogSec)) "${host}: desktops must not enable the hardware watchdog")
          (check (
            !(lib.elem "ipmi_watchdog" c.boot.kernelModules)
          ) "${host}: desktops must not load ipmi_watchdog")
        ]
    )
  ) (servers ++ desktops);

  r730Checks = [
    (check (
      (svc "r730" "nemochonk-inference").OOMScoreAdjust or null == 500
    ) "r730: nemochonk-inference must be a preferred OOM victim")
    (check (
      ((svc "r730" "nemochonk-inference").ManagedOOMPreference or null) != "omit"
    ) "r730: nemochonk-inference must not be exempt from oomd")
  ];

  checks = hostChecks ++ r730Checks;
in
builtins.deepSeq checks hosts.r820.pkgs.runCommand "reliability-config-check" { } ''
  touch $out
''
