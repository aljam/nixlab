# Watchdog and out-of-memory protection

Module: [`modules/features/reliability.nix`](../../modules/features/reliability.nix), imported by `roles/common.nix`.

## Out-of-memory protection (all hosts)

- `systemd-oomd` manages `-.slice`, `system.slice` and the user slices. Under
  sustained memory pressure it kills the cgroup that causes the pressure,
  before the host thrashes and the kernel OOM killer steps in.
- Protected units (`ManagedOOMPreference=omit`, `OOMScoreAdjust=-900`):
  `sshd`, `nix-daemon`, `tailscaled`, `postgresql`, `matrix-synapse`,
  `vaultwarden`, `upsd`, `upsmon`, `upsdrv`, `prometheus`, `alertmanager`,
  where each one runs.
- Preferred victims: `qwen-inference` and `inkling-inference`
  (`OOMScoreAdjust=500`) when enabled. Both are off, and the running
  `nemochonk-inference` is not in the list, so r730 has no preferred victim.
- zram swap: 50% of RAM on the desktops (used before their disk swap
  partition), 25% of RAM capped at 8 GiB on the servers, which have no disk
  swap. The cap keeps compressed swap from competing with the ZFS ARC on r730
  and r730xd or taking a large share of r730's RAM.

```fish
oomctl
zramctl
swapon --show
journalctl -u systemd-oomd -b
systemctl show sshd -p ManagedOOMPreference -p OOMScoreAdjust
```

oomd logs every kill to the journal (`systemd-oomd killed ...`), and every
host ships its journal to Loki on r730xd.

## Hardware watchdog (servers only)

PID 1 pets the iDRAC BMC watchdog through `ipmi_watchdog`. If the kernel or
PID 1 stops responding for 30 s, the BMC resets the server.

Why the BMC watchdog and not the chipset one: a PowerEdge has two watchdogs,
the Intel chipset watchdog (`iTCO_wdt`) and the iDRAC BMC watchdog. Dell's
default BIOS setting "OS Watchdog Timer" disables the chipset watchdog, so
`iTCO_wdt` could own `/dev/watchdog` without being able to reset the machine.
Dell documents the BMC watchdog for systemd. `iTCO_wdt` is blacklisted so it
cannot take `/dev/watchdog` first.

During shutdown and reboot the timeout is raised to 10 minutes
(`RebootWatchdogSec`, `KExecWatchdogSec`), so a slow ZFS export, PostgreSQL
stop or libvirt guest shutdown is not cut off by a reset.

The desktops do not use a watchdog. oryx is a laptop that suspends, desktop
watchdog drivers vary, and a desktop hang is noticed right away.

```fish
systemctl show -p RuntimeWatchdogUSec -p RebootWatchdogUSec -p KExecWatchdogUSec
sudo wdctl
lsmod | grep -e ipmi_watchdog -e iTCO_wdt
sudo ipmitool mc watchdog get
journalctl -b | grep -i watchdog
```

`wdctl` should show the IPMI watchdog, and `ipmitool mc watchdog get` should
report the timer as running with a use of SMS/OS.

If a server reboots unexpectedly about every 30 s after this change, the BMC
watchdog is not being petted or something else drives it. Check whether the
iDRAC "Automatic System Recovery" watchdog is enabled (iDRAC Settings >
iDRAC Service Module setup). To back out, set
`modules.features.reliability.hardwareWatchdog = false;` on that host or
revert the change, then redeploy.
