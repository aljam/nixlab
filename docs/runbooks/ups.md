# UPS (NUT)

One APC Smart-UPS 2200 (rack, USB, ID `051d:0003`) powers the servers. Network UPS Tools (NUT) reads it on **r820** and makes **r730** and **r730xd** shut down cleanly before r820 does. The desktops (navi, oryx) are not on this UPS and are not part of it.

- Module: `modules/features/ups.nix`, imported by `server-core` and enabled on the three servers. `r820` sets `role = "primary"`. `r730` and `r730xd` use the default `role = "secondary"`.
- Secrets: `secrets/ups.yaml`, keys `ups-primary-password` and `ups-secondary-password`, encrypted for the operator, r820, r730 and r730xd. The primary password belongs to the upsd user that may trigger a forced shutdown and is used only by r820's upsmon. The secondary password is used by r730 and r730xd. Because they share one file, r730 and r730xd can technically also decrypt the primary password; they never declare it.
- Monitoring: Prometheus job `nut` (r820:9199) and `ups-rules.yml`.

## Shutdown sequence

1. Mains fails. The UPS goes on battery (`OB`). `UpsOnBattery` fires after a minute. Nothing shuts down yet.
2. The driver flags the battery low (`LB`) when the UPS estimates less than **5 minutes** of runtime (`override.battery.runtime.low = 300`) or less than **30 %** charge (`override.battery.charge.low = 30`). `ignorelb` makes the driver use these values instead of the UPS's own flag, which only allows about two minutes.
3. `OB` and `LB` together make upsd set the forced-shutdown (FSD) flag.
4. r730 and r730xd see FSD, log out of upsd and shut down at once (`FINALDELAY` 5 s).
5. r820's upsmon waits up to `HOSTSYNC` (15 s) for them to log out, then shuts r820 down and creates `/run/killpower`.
6. At the end of r820's shutdown `ups-killpower` sends the kill-power command. The UPS cuts its outlets after `offdelay` = 120 s, which gives r730xd time to finish stopping ZFS and PostgreSQL clients. It switches them back on `ondelay` = 300 s after mains has returned, so the servers boot again by themselves if the BIOS is set to power on after AC loss.

Why these numbers: five minutes of margin is more than the shutdown path needs (roughly a minute for r820 plus `HOSTSYNC` of 15 s and the 2 minute off delay), and runtime estimates drop fast under load. The live runtime estimate on r820 is about 480 seconds at full charge, so a 10 minute threshold kept `ups.status` at `OL LB` even on mains. A short outage rides through on battery and nothing shuts down. A secondary never cuts UPS power itself: `ups-killpower` and the driver only exist on r820. If r820 is down for a reboot, the secondaries only log a lost-connection warning, and shut down only if the UPS was already on battery when contact was lost. Tune the thresholds with `modules.features.ups.lowBattery.runtimeSeconds` and `chargePercent`.

## Create the secret file (once, before merging)

```fish
cd ~/nixlab; and git fetch; and git switch feat/ups-nut; and git pull
openssl rand -hex 32    # primary password; copy it
openssl rand -hex 32    # secondary password; copy it
sops secrets/ups.yaml   # new file, two top-level lines:
#   ups-primary-password: <first value>
#   ups-secondary-password: <second value>
git add secrets/ups.yaml
git commit -m "secrets: add ups passwords"; and git push
```

Save both in Vaultwarden. Until `secrets/ups.yaml` exists, the builds of r820, r730 and r730xd, and `check-sops-recipients.py` and `check-sops-usage.py`, fail by design.

## Deploy

Order matters: r820 first (it runs upsd), then the secondaries.

```fish
cd ~/nixlab; and git switch main; and git pull
nix run .#deploy -- (git rev-parse HEAD) r820
nix run .#deploy -- (git rev-parse HEAD) r730
nix run .#deploy -- (git rev-parse HEAD) r730xd
```

## Verify

On r820:

```fish
lsusb | grep -i american
systemctl status upsd upsdrv upsmon prometheus-nut-exporter
upsc ups@127.0.0.1
upsc ups@127.0.0.1 ups.status battery.charge battery.runtime ups.load
sudo ss -ltnp | grep -E ':(3493|9199)'
```

`ups.status` should be `OL` (plus `CHRG` while charging). upsd must listen on `127.0.0.1:3493` and `192.168.1.4:3493` only. On r730 and r730xd:

```fish
systemctl status upsmon
upsc ups@192.168.1.4 ups.status
journalctl -u upsmon -n 20 --no-pager
```

The journal should show the login to `ups@192.168.1.4` as secondary and no "communications lost" messages. From a host that is not in the allow list (for example navi), `nc -zv -w3 192.168.1.4 3493` must time out. In Grafana or Prometheus, the `nut` target should be up and `network_ups_tools_ups_status{flag="OL"}` should be 1.

## Test without shutting anything down

- Read-only checks above. They exercise USB, driver, upsd, the firewall and both upsmon logins.
- Brief mains pull: first confirm `upsc ups@127.0.0.1 battery.runtime` is well above 300 (seconds) and `battery.charge` is above 30. Then unplug the UPS from the wall for about a minute and plug it back in. `ups.status` becomes `OB DISCHRG`, r730 and r730xd log "on battery" in `journalctl -u upsmon`, and `UpsOnBattery` fires after a minute. Nothing shuts down because the battery is not low. If runtime is not above 300 seconds at your load, this test would trigger a real shutdown: do not run it.
- Do not run `upsmon -c fsd` on r820 as a test. It is a real forced shutdown of r730, r730xd and then r820, and it cuts the UPS outlets at the end. Use it only in a maintenance window when a full shutdown test is wanted.

## Failure modes

| Symptom | Check |
|---|---|
| `upsdrv.service` failed, "No matching HID UPS found" | `lsusb` shows `051d:0003`? Reseat the cable. Check `journalctl -u upsdrv`. If the product ID differs, set `modules.features.ups.productId`. |
| `UpsUnreachable` | `systemctl status upsd upsdrv prometheus-nut-exporter` on r820; `upsc ups@127.0.0.1`. |
| Secondary logs "login failed" | The `ups-secondary-password` value changed on r820 but not yet on the secondary. Deploy both. |
| Secondary logs "communications lost" | r820 down, or the port-3493 rule is missing. `nft list ruleset | grep 3493` on r820. |
| Servers did not come back after an outage | BIOS "AC power recovery" must be On or Last. The UPS switches its outlets on `ondelay` seconds after mains returns. |

## Not verified on real hardware

The configuration builds and the repository checks pass, but the first run on the real UPS is the test of: the `usbhid-ups` options `ignorelb`, `override.*`, `offdelay` and `ondelay` on this Smart-UPS model, the systemd sandbox of `upsd`, and the end-to-end shutdown order.
