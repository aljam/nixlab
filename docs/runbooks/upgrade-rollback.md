# Upgrade rollback

Every host pulls `main` at 04:00 (`modules/features/automatic-updates.nix`). CI proves a commit evaluates and builds; it cannot prove the host still works. `modules/features/upgrade-rollback.nix` adds a health gate: if a critical service is down after a nightly upgrade, the host switches back to the system it ran before and refuses to apply the same revision again.

- Module: `modules/features/upgrade-rollback.nix` (imported by every host through `roles/common.nix`, **disabled unless a host enables it**), logic in `upgrade-rollback.sh` (shellcheck-clean; installed as `nixlab-upgrade-rollback`).
- Enabled on: the three servers, **r820**, **r730** and **r730xd**. The desktops (navi, oryx) stay off.
- Tests: `tests/upgrade-rollback.nix` (shellcheck, wiring of `nixos-upgrade`, and the script against stubbed systemctl/nix-env/git).
- Alert: `UpgradeCheckFailed` (`upgrade-rollback-rules.yml`), plus `SystemdUnitFailed` for `nixlab-upgrade-healthcheck.service`.

## How it works

1. **04:00, before the upgrade.** `nixos-upgrade` runs `nixlab-upgrade-rollback gate` (ExecCondition). If the tip of `main` is the revision that was rolled back, the upgrade is skipped (the unit shows "condition failed", not "failed"). If `main` has moved, the mark is dropped. If GitHub cannot be read, the upgrade runs as before.
2. **Start of the upgrade.** `prepare` (ExecStartPre, failure ignored) checks the critical units. If all are active, the running system becomes **known-good**. If one is already down, there is no known-good and no rollback this time: the upgrade may be the fix. It also sets the **upgrading** flag.
3. **After the upgrade, success or failure.** `OnSuccess` and `OnFailure` start `nixlab-upgrade-healthcheck.service`. It does nothing if the system is unchanged (a failed build, no network). Otherwise it waits `settleSeconds` (180), then re-checks every 15 s for up to `timeoutSeconds` (600) until every critical unit is active.
   - **Pass:** the new system becomes known-good, the flag is cleared.
   - **Fail:** the new system's commit is written to `bad-rev`, then `nix-env --set <known-good>` makes the old system the newest generation (so the boot default follows, lanzaboote included) and its `switch-to-configuration switch` runs in its own transient unit. The healthcheck unit exits 1, so `SystemdUnitFailed` fires, and `UpgradeCheckFailed` fires from the metric.
4. **After a reboot.** The same check runs at boot (`wantedBy = multi-user.target`). It acts only if the upgrading flag is still set, which happens when a reboot (a manual one, or `allowReboot` if it is ever enabled) cut a check short. If the rollback target has a different kernel and `allowReboot` is true it reboots once into it; with `allowReboot = false` (today) it never reboots.

## Decisions

| Question | Choice | Why |
|---|---|---|
| Which switches can be rolled back? | Only ones started by `nixos-upgrade` | `prepare` is the only thing that sets the flag. A manual `deploy-rebuild` or `nixos-rebuild` never does, so an operator watching a deploy is never overruled. A switch during the settle wait cancels the check. |
| Rollback target | The system recorded as healthy just before the upgrade | Not "the previous generation": a manual deploy in between would be skipped, and an already-broken host would "roll back" to its broken state. |
| Loops | None possible | The bad commit is recorded, the gate skips it until `main` moves, and the flag is cleared before the switch. Rolling back clears the flag; the next 04:00 run skips. A stale flag (over 24 h) is ignored. |
| Which hosts | The servers: r820 first, then r730 and r730xd | Nobody is watching a server at 04:00. Desktops are better left off: Allen is there and can pick a generation at the boot menu, and switching a running Hyprland or KDE session is riskier than a server. Navi's Secure Boot works with a rollback (it is a normal switch). |
| What counts as unhealthy | A critical unit not active at the end of the timeout | Not "any failed unit": a flaky backup timer must not undo an upgrade. |
| Kernel panic or boot loop | Not handled here | That is the hardware watchdog's job; the generation still boots from the menu. |

## Critical units

The default is derived from what the host runs: `sshd`, `tailscaled`, PostgreSQL, Forgejo, Kanidm, Synapse, Prometheus, nginx, Grafana, Loki, Vaultwarden, Jellyfin, and `upsmon`/`upsd`. For r820 that is `sshd`, `postgresql`, `forgejo`, `kanidm`, `upsmon`, `upsd`. A host that sets `criticalUnits` replaces the derived list, so it repeats what it keeps:

| Host | Critical units | Why |
|---|---|---|
| r820 | `sshd`, `postgresql`, `forgejo`, `kanidm`, `upsmon`, `upsd` (derived) | Access, the Matrix and PeerTube databases, the git mirror, sign-in, the UPS primary |
| r730 | `sshd`, `upsmon`, `nemochonk-inference`, `gpu-fan-control` | Access, the UPS shutdown, the inference server, and the fan control that keeps the P40s cool. `qwen-inference` and `inkling-inference` are disabled |
| r730xd | `sshd`, `upsmon`, `matrix-synapse`, `prometheus`, `nginx`, `grafana`, `loki`, `vaultwarden`, `jellyfin`, `alertmanager`, `ntfy-alert-relay`, `peertube`, `redis-peertube`, `podman-livekit`, `podman-lk-jwt-service` | Access, the UPS shutdown, Matrix and its calls, monitoring and alert delivery, logs, passwords, PeerTube, media playback. Left out: `minecraft-server-neoforge` (until first start is confirmed) and the media stack (servarr, downloaders, radio, urbit, homepage), whose failure does not mean the upgrade broke the host |

All three use the default 180 s settle and 600 s timeout. On r730 a model load keeps `nemochonk-inference` active (it is `Type = simple`, active as soon as the process starts), so it needs no extra time. If a unit is slow to come up after a switch, raise `settleSeconds` or `timeoutSeconds` on that host.

Example of a host list:

```nix
modules.features.upgrade-rollback.criticalUnits = [
  "sshd.service"
  "upsmon.service"
  "nemochonk-inference.service"
];
```

A name that is not a service on the host fails the build (a typo would roll back every upgrade). Do not list oneshots that exit.

## State

`/var/lib/nixlab-upgrade-rollback` (root only): `known-good`, `upgrading`, `bad-rev`, `last-check`. The textfile metrics are in `/var/lib/node-exporter/textfile/nixlab-upgrade-rollback.prom`. See it all with:

```fish
sudo nixlab-upgrade-rollback status
journalctl -u nixos-upgrade -u nixlab-upgrade-healthcheck -u nixlab-upgrade-rollback-switch --since yesterday
```

## Clear a bad-revision mark

The mark clears itself the first time `main` has a different tip. To retry the same revision (the cause was transient, or you fixed the host by hand), or to silence the alert:

```fish
sudo nixlab-upgrade-rollback clear
sudo systemctl start nixos-upgrade.service    # optional: retry now
```

## Turn it off for a night

Set `modules.features.upgrade-rollback.enable = false;` in a pull request. Do not stop `nixos-upgrade.timer` ([Deployment](../DEPLOYMENT.md#roll-back)).

## First deploy and how to test it

The first upgrade after enabling the module is applied by the old `nixos-upgrade` unit, so it is **not protected**. Deploy that one by hand:

```fish
cd ~/nixlab; and git switch main; and git pull
nix run .#deploy -- (git rev-parse HEAD) r820
ssh r820
sudo nixlab-upgrade-rollback status
systemctl cat nixos-upgrade | grep -e ExecCondition -e ExecStartPre -e OnSuccess -e OnFailure
```

Safe tests, in order. None of them stops a service.

1. **Gate (changes nothing but the mark).** Pretend the current tip of `main` is bad:
   ```fish
   set tip (git ls-remote https://github.com/Aljam/nixlab.git refs/heads/main | awk '{print $1}')
   echo $tip | sudo tee /var/lib/nixlab-upgrade-rollback/bad-rev
   sudo systemctl start nixos-upgrade.service; systemctl status nixos-upgrade.service | head -5
   sudo nixlab-upgrade-rollback clear
   ```
   The unit reports the condition failed and the journal says "skipping the upgrade".
2. **Dry-run rollback.** Needs a second generation to roll back to. Take the previous one as the pretend known-good, then simulate a failure without acting:
   ```fish
   sudo nix-env --list-generations -p /nix/var/nix/profiles/system | tail -3   # note the second newest number, N
   sudo nixlab-upgrade-rollback prepare
   set prev (readlink -f /nix/var/nix/profiles/system-N-link)
   echo $prev | sudo tee /var/lib/nixlab-upgrade-rollback/known-good
   sudo nixlab-upgrade-rollback check --now --dry-run --simulate-failure; echo exit=$status
   sudo nixlab-upgrade-rollback clear
   ```
   Expect "UNHEALTHY ... simulated-failure", "dry run: would roll back to /nix/store/...", exit 1, and nothing changed.
3. **Real rollback (optional).** Only when the previous generation also contains this module (for example after the next manual deploy), because rolling back to one without it removes the tool. Same as step 2 without `--dry-run` and with `--simulate-failure`. r820 switches to the older system, `bad-rev` is set, `UpgradeCheckFailed` fires. Then redeploy and clear:
   ```fish
   sudo nixlab-upgrade-rollback check --now --simulate-failure
   sudo nixlab-upgrade-rollback status
   # back on your workstation
   nix run .#deploy -- (git rev-parse HEAD) r820
   sudo nixlab-upgrade-rollback clear     # on r820
   ```
4. **Normal night.** The next 04:00 run: `journalctl -u nixlab-upgrade-healthcheck` shows either "the upgrade did not change the running system" or "healthy: ... is the new known-good".

## Limits

- It checks only the listed units. A broken service that is not listed is not noticed.
- It does not undo state: database migrations, ZFS changes and data written by the new version stay.
- It cannot help if the host hangs or never comes back; that is the hardware watchdog.
- If the rollback target was garbage collected, it cannot roll back; it still marks the revision and alerts.
- Revert or fix `main` afterwards. A rollback holds only until `main` moves.
