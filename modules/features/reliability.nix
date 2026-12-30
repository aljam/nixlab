# Reliability baseline: out-of-memory protection on every host, and a
# hardware watchdog on the Dell PowerEdge servers.
#
# Out of memory
#   systemd-oomd itself is on by default in this nixpkgs, but it only acts on
#   slices that opt in, and none did. All three slice groups now opt in, so
#   under sustained memory pressure oomd kills the cgroup that causes it
#   instead of letting the host thrash until the kernel OOM killer steps in.
#   Critical services are exempt (ManagedOOMPreference=omit) and are made
#   unlikely kernel-OOM victims (OOMScoreAdjust=-900).
#   zram gives compressed swap in RAM. It lets cold pages move out of the way
#   before anything is killed, and it gives oomd's swap-usage trigger
#   something to watch on the servers, which have no disk swap.
#
# Hardware watchdog (servers only)
#   PID 1 pets the watchdog. If the kernel or PID 1 hard-hangs, the watchdog
#   resets the server instead of leaving it down until someone notices.
#   Not enabled on the desktops: oryx is a laptop that suspends, desktop
#   watchdog hardware varies, and a hung desktop is noticed right away.
{
  config,
  lib,
  ...
}:
let
  cfg = config.modules.features.reliability;

  # Long-running units that should survive memory pressure. Each is gated on
  # the option that enables it, so no empty unit is created on hosts that do
  # not run it. (Reading config.systemd.services here would recurse, because
  # this module writes to it.) The operator deploy path is sshd plus
  # nix-daemon, and Prometheus reaches the desktops through tailscaled.
  features = config.modules.features;
  ups.enable = features.ups.enable or false;
  ups.role = features.ups.role or null;
  protected =
    lib.optional config.services.openssh.enable "sshd"
    ++ [ "nix-daemon" ]
    ++ lib.optional config.services.tailscale.enable "tailscaled"
    ++ lib.optional config.services.postgresql.enable "postgresql"
    ++ lib.optional config.services.matrix-synapse.enable "matrix-synapse"
    ++ lib.optional (config.services.vaultwarden.enable or false) "vaultwarden"
    ++ lib.optionals ups.enable (
      [ "upsmon" ]
      ++ lib.optionals (ups.role == "primary") [
        "upsd"
        "upsdrv"
      ]
    )
    ++ lib.optional config.services.prometheus.enable "prometheus"
    ++ lib.optional config.services.prometheus.alertmanager.enable "alertmanager";

  # The LLM servers hold most of r730's RAM while a model is loaded, so they
  # are the preferred victims: losing a model server is recoverable, losing
  # the host is not.
  preferredVictims =
    lib.optional (features.nemochonkInference.enable or false) "nemochonk-inference"
    ++ lib.optional (features.qwenInference.enable or false) "qwen-inference"
    ++ lib.optional (features.inklingInference.enable or false) "inkling-inference";
in
{
  options.modules.features.reliability = {
    hardwareWatchdog = lib.mkEnableOption ''
      a hardware watchdog that resets the host when the kernel or PID 1 hangs.
      Enabled on the Dell PowerEdge servers through dell-poweredge.nix
    '';

    zramMemoryPercent = lib.mkOption {
      type = lib.types.ints.positive;
      default = 25;
      description = "zram size as a percentage of RAM.";
    };

    zramMemoryMax = lib.mkOption {
      type = lib.types.nullOr lib.types.ints.positive;
      default = null;
      description = "Optional cap on the zram size in bytes. The smaller of this and zramMemoryPercent applies.";
    };
  };

  config = lib.mkMerge [
    {
      systemd.oomd = {
        enable = true;
        enableRootSlice = true;
        enableSystemSlice = true;
        enableUserSlices = true;
      };

      zramSwap = {
        enable = true;
        memoryPercent = cfg.zramMemoryPercent;
        memoryMax = cfg.zramMemoryMax;
      };

      systemd.services =
        lib.genAttrs protected (_: {
          serviceConfig = {
            ManagedOOMPreference = "omit";
            OOMScoreAdjust = -900;
          };
        })
        // lib.genAttrs preferredVictims (_: {
          serviceConfig.OOMScoreAdjust = 500;
        });
    }

    (lib.mkIf cfg.hardwareWatchdog {
      # Dell PowerEdge machines have two watchdogs: the Intel chipset one
      # (iTCO_wdt) and the iDRAC BMC one (ipmi_watchdog). The BIOS option
      # "OS Watchdog Timer" for the chipset watchdog is disabled by default, so
      # iTCO_wdt may register /dev/watchdog without being able to reset the
      # machine. Dell documents the BMC watchdog for systemd, so use that one
      # and keep the chipset driver from taking /dev/watchdog first.
      # The flake does not install the iDRAC Service Module, whose "Automatic
      # System Recovery" also drives the BMC watchdog.
      boot.kernelModules = [ "ipmi_watchdog" ];
      boot.blacklistedKernelModules = [ "iTCO_wdt" ];

      systemd.settings.Manager = {
        WatchdogDevice = "/dev/watchdog";
        # If PID 1 stops petting for 30 s, the BMC resets the server.
        RuntimeWatchdogSec = "30s";
        # During shutdown and reboot the timeout is raised, so a slow stop
        # (ZFS export on r730 and r730xd, PostgreSQL on r820, libvirt guests)
        # is not cut off by a reset. systemd keeps petting until the end.
        RebootWatchdogSec = "10min";
        KExecWatchdogSec = "10min";
      };
    })
  ];
}
