# Modules

Reference for the custom NixOS modules under `modules/`. It covers where each module lives, how it is enabled, its options, and security-relevant behaviour. Host composition is in [Hosts](HOSTS.md); how modules are wired into the flake is in [Flake architecture](FLAKE.md).

This page documents `main` at commit `abb49ec`, based on static reading. Changes proposed by open pull requests are marked and collected in [Pending changes](PENDING-CHANGES.md).

- [Module types](#module-types)
- [Enablement patterns](#enablement-patterns)
- [Catalogue](#catalogue)
- [Option reference](#option-reference)
- [Storage and backup](#storage-and-backup)
- [Observability modules](#observability-modules)
- [Security modules and assertions](#security-modules-and-assertions)
- [Usage examples](#usage-examples)
- [Observations](#observations)
- [Adding a module](#adding-a-module)

## Module types

| Directory | Purpose | Imported by |
|---|---|---|
| `modules/roles/` | Host archetypes. A role is a list of imports plus shared settings | Host `configuration.nix` files |
| `modules/features/` | One capability each. Most are optional modules with options under `modules.features.<name>` | Roles and hosts |
| `modules/hardware/` | Vendor or chassis specifics: `dell-poweredge.nix`, `navi-desktop.nix`, `system76-laptop.nix` | Hosts |

Role composition is in [Hosts](HOSTS.md#roles). The mapping from module to host is derived from the import graph, not from comments.

## Enablement patterns

Three patterns coexist. Check which one a module uses before assuming that importing it is harmless.

| Pattern | Meaning | Examples |
|---|---|---|
| Option-gated | The module declares an enable option and wraps its `config` in `lib.mkIf`. Importing without enabling does nothing. Enable options live under `modules.features.<name>.enable` unless noted | `restic-backup`, `postgres`, `inkling-inference` (`inklingInference`), `disk-health`, `drift-monitoring`, `tailscale-health`, `nix-gc`, `gpu-fan-control` (`gpuFanControl`), `homepage`, `vaultwarden`, `peertube`, `radio`, `radio-visualizer`, `static-site`, `minecraft-fabric`, `recyclarr`, `power-profiles`, `backup-assurance`, `opendeck`, `syncthing`, `grafana`, `autobrr`, `prometheus-server`, `prometheus-alerts`, `node-exporter`, `reverse-proxy-backends`, `zfs-base`, `nvidia-headless`, `urbit`, `libvirt`. Outside that namespace: `servarr.enable`, `services.nixlab.loki.enable`, `services.nixlab.logShipping.enable` |
| Imported means enabled | No enable option. Importing the file turns the service on | `matrix-synapse`, `matrix-rtc`, `ssh`, `audit-logging`, `automatic-updates`, `boot`, `nix-cache`, `sops`, `security-policy`, `systemd-hardening`, and desktop-session modules imported by `desktop-node` |
| Mixed | Always applies a baseline and gates extras behind options | `reliability`: oomd and zram are always on; `hardwareWatchdog` is optional |

Where gated modules are enabled: `roles/media-node.nix` sets `modules.features.homepage.enable` and `servarr.enable`; `roles/server-core.nix` sets the libvirt remote-management options; `roles/common.nix` enables log shipping with `mkDefault`; hosts enable the rest. Importing a gated module without enabling it is a silent no-op, which is how `recyclarr` ended up imported and disabled ([KG-16](KNOWN-GAPS.md#kg-16-recyclarr-is-disabled-and-incomplete)).

Consequences:

- Removing an imported-means-enabled module from a role or host disables the service. Check the host and the public-endpoint inventory first ([Networking](NETWORKING.md#public-services)).
- Several tests evaluate only hosts that enable a feature and pass vacuously otherwise ([Testing and CI](TESTING-AND-CI.md#coverage-limits)).
- `mkDefault` is used for shared defaults such as the Loki log shipping in the common role, so a host can override it.

### Shared arguments and helpers

| Name | Defined in | Purpose |
|---|---|---|
| `mkSecret` | `modules/features/sops.nix` (`_module.args.mkSecret`) | Wraps a `sops.secrets.<name>` declaration. Requires `name`, `sopsFile`, `owner`, `group`; sets `mode = "0400"`; defaults `restartUnits = [ ]` and `neededForUsers = false`. See [Secrets](SECRETS.md) |
| `networking.fleet.<host>` | `modules/features/networking-options.nix` | Per-host address model: `ip`, optional `lanIp` and `zpool`. Includes `proxy` and `nas` entries that are not NixOS hosts |
| `networking.proxyBackendPorts` | same | Ports that the reverse proxy may reach on a host. Drives the firewall rules in `reverse-proxy-backends.nix` and the public-endpoint checks |
| `networking.internalOnlyPorts` | same | Ports that must never be added to `proxyBackendPorts` (asserted in `security-policy.nix`) |
| `networking.servicesBindAddress` | same | Address that services bind to. Asserted not to be `0.0.0.0` or `::` |
| `roles.security.systemdHardenedServices` | `systemd-hardening.nix` | List of unit names that receive the sandbox baseline with `mkDefault` values |

## Catalogue

Status values: Active means imported by a role or host on `main`. Orphan means no host or role imports the file. Test-only means only a test imports it.

### Core and security (every host)

| Module | Kind | What it does | Notes |
|---|---|---|---|
| `roles/common.nix` | Role | Imports boot, log-agent, networking-options, nix-cache, sops, ssh, security-policy, systemd-hardening, audit-logging, automatic-updates | Sets the hostname from the flake argument and enables Loki log shipping by default ([Networking](NETWORKING.md#loki)) |
| `boot.nix` | Imported means enabled | GRUB with EFI support, `systemd-boot` disabled | Desktops also set GRUB graphics modes in `modules/hardware/`. `navi` and `oryx` turn GRUB off through `secure-boot.nix` |
| `ssh.nix` | Imported means enabled | Key-only SSH, no root login, `AllowGroups` `wheel` plus `deploy` when the deploy user is enabled, no forwarding, modern KEX, ciphers and MACs, fail2ban `sshd` jail, `users.mutableUsers = false` | Assertions keep password, interactive and root login off |
| `sops.nix` | Imported means enabled | `mkSecret` helper, SOPS defaults, approved-file allowlist, assertions on explicit file, owner and group | [Secrets](SECRETS.md) |
| `security-policy.nix` | Imported means enabled | Cross-cutting assertions (see [below](#security-modules-and-assertions)); declares `roles.server.enable` and `roles.security.sopsExpectedOwners` | |
| `systemd-hardening.nix` | Imported means enabled | Sandbox baseline for units listed in `roles.security.systemdHardenedServices`, asserts every listed unit exists | |
| `audit-logging.nix` | Imported means enabled | Kernel audit and `auditd`; persistent journal with `SystemMaxUse=2G`, `KeepFree=1G`, `MaxRetentionSec=30day` | |
| `automatic-updates.nix` | Imported means enabled | `system.autoUpgrade` from `github:Aljam/nixlab/main` at 04:00 with 30 minutes random delay, no reboot | Assertions forbid disabling it and enabling reboots. See [Updates](UPDATES.md) |
| `nix-cache.nix` | Imported means enabled | Five trusted substituters and keys (cache.nixos.org, aljam, nix-community, nix-gaming, hyprland) with assertions for duplicates and non-HTTPS URLs | [Cachix and builds](../CACHIX.md) |
| `deploy-user.nix` | Added in `flake.nix` | Dedicated `deploy` user and the forced-command `deploy-rebuild` path | Options under `roles.security.deployUser`; see [Deployment](DEPLOYMENT.md) |
| `networking-options.nix` | Imported means enabled | Fleet address model, domains, ports (see [helpers](#shared-arguments-and-helpers)) | |
| `log-agent.nix` | Option-gated (`services.nixlab.logShipping`) | Grafana Alloy ships the systemd journal to Loki | Default URL is loopback. The common role enables it with `mkDefault` and points it at the monitoring server |
| `pfsense-root-ca.nix` | Imported by `matrix-synapse.nix` | Declares secret `pfsense-root-ca-matrix` (owner `matrix-synapse`) from `secrets/matrix.yaml` | Matrix Synapse uses the CA to verify PostgreSQL TLS |

### Server roles and features

| Module | Kind | What it does | Hosts |
|---|---|---|---|
| `roles/server-core.nix` | Role | Imports host-baseline (enabled), node-exporter, disk-health (enabled, `autoDiscover = true`), reverse-proxy-backends; static address on `eno1`, nftables, Podman | all three servers |
| `roles/storage-node.nix` | Role | Imports `sanoid` and `zfs-base` | r730, r730xd |
| `roles/media-node.nix` | Role | Imports the media and observability stack (see [Hosts](HOSTS.md#shared-stack-on-every-server)). | r730xd |
| `node-exporter.nix` | Option-gated | Node exporter with a textfile directory at `/var/lib/node-exporter/textfile`, bound to the host address | all hosts |
| `reverse-proxy-backends.nix` | Option-gated | Generates nftables `extraInputRules`: one rule per `proxyBackendPorts` entry from the proxy address, plus Prometheus scrape rules for node exporter and smartctl exporter | servers only. Merged [#931](https://github.com/aljam/nixlab/pull/931) removed the inert desktop import (desktops use iptables) |
| `libvirt.nix` | Option-gated | libvirtd with swtpm, `qemu_kvm`, bridge `virbr0` allowed; `gui.enable`, `remoteManagement.enable` and `adminUsers` are optional | `r820` and the desktops. Desktops enable the GUI |
| `sanoid.nix` | Option-gated | Snapshots. See [Storage and backup](#storage-and-backup) | r730, r730xd |
| `zfs-base.nix` | Option-gated | ZFS scrub and root-import defaults | r730, r730xd |
| `nvidia-headless.nix` | Option-gated | Proprietary `legacy_580` driver, no X, persistence daemon, `nouveau` blacklisted | r730, r730xd |
| `gpu-fan-control.nix` | Option-gated | GPU-temperature-driven IPMI fan control | r730 ([conflict](hosts/r730.md#hardware-control)) |
| `inkling-inference.nix` | Option-gated | llama.cpp server for Inkling, built on `llama-inference.nix` | r730, disabled (kept for rollback) ([details](hosts/r730.md#inkling-inference)) |
| `qwen-inference.nix` | Option-gated | llama.cpp server for Qwen4 on port 8003, built on `llama-inference.nix` | r730, enabled |
| `llama-inference.nix` | Helper | Shared llama.cpp service module imported by the Qwen4, Inkling, and NemoChonk modules; not imported by a host directly | r730 (through those modules) |
| `p40-llama-cpp.nix` | Helper | Shared P40 CUDA 12.9 `llama-cpp` package override used by Inkling and NemoChonk | r730 (through those modules) |
| `postgres.nix` | Option-gated | PostgreSQL with TLS and generated `pg_hba` | r820 ([details](hosts/r820.md#postgresql)) |
| `reliability.nix` | Imported by `common`; watchdog option set by `dell-poweredge` | systemd-oomd on all slices, zram swap, OOM protection for critical services, BMC hardware watchdog on the servers. [`runbooks/reliability.md`](runbooks/reliability.md) | oomd and zram on all hosts; watchdog on r820, r730, r730xd |
| `huggingface-cli.nix` | Option-gated | Installs `huggingface-hub` | r730, navi |
| `deploy-user.nix`, `nix-gc` | see core and below | | |

### Media and application features (r730xd, via `media-node`)

Details and ports are in [r730xd](hosts/r730xd.md) and [Public services](PUBLIC_SERVICES.md).

| Module | Provides |
|---|---|
| `servarr.nix` | Sonarr, Radarr, Prowlarr, Lidarr, Bazarr, Seerr, Jellyfin, qBittorrent, Shoko; imports `media-storage.nix` |
| `autobrr.nix` | Option-gated Autobrr bound to loopback (asserted not `0.0.0.0`) |
| `recyclarr.nix` | Imported by `media-node` but disabled: nothing sets `modules.features.recyclarr.enable`. The module body only declares the `radarr_api_key` secret and lists `recyclarr` in `roles.security.systemdHardenedServices`. It defines no service, timer or configuration file, so enabling it would add a hardened but empty unit stub and still not run Recyclarr ([KG-16](KNOWN-GAPS.md#kg-16-recyclarr-is-disabled-and-incomplete)) |
| `homepage.nix` | Homepage dashboard |
| `vaultwarden.nix` | Vaultwarden on `servicesBindAddress`, port 8222 |
| `ups.nix` | NUT for the rack UPS: r820 is the primary (USB driver, upsd on loopback and its LAN address, upsmon, Prometheus exporter); r730 and r730xd are secondaries that shut down first. [`runbooks/ups.md`](runbooks/ups.md) |
| `upgrade-rollback.nix`, `upgrade-rollback.sh` | Health gate around the nightly upgrade: if a critical unit is down afterwards, the host switches back to the last known-good system and skips that revision until `main` moves. Imported everywhere, enabled on the servers r820, r730 and r730xd. [`runbooks/upgrade-rollback.md`](runbooks/upgrade-rollback.md) |
| `kanidm.nix` | Kanidm single sign-on (OIDC provider) on `servicesBindAddress`, port 8443 (HTTPS with a self-signed backend certificate), `auth.derezzed.info` through HAProxy. Groups, the `aljam` person and the Grafana and Jellyfin OAuth2 clients are provisioned declaratively. Imported by r820. [`runbooks/sso.md`](runbooks/sso.md) |
| `forgejo.nix` | Private Forgejo on `servicesBindAddress`, port 3000, with an automatic pull mirror of the GitHub repository. Imported by r820. [`runbooks/forgejo.md`](runbooks/forgejo.md) |
| `forgejo-runner.nix` | One Forgejo Actions runner (host mode, one job at a time) that runs `.forgejo/workflows/ci.yml` on the mirror. Imported by r820. [`runbooks/forgejo.md`](runbooks/forgejo.md#actions-runner-ci-on-r820) |
| `matrix-synapse.nix`, `matrix-rtc.nix` | Matrix homeserver, and LiveKit plus JWT service in Podman |
| `peertube.nix` | PeerTube with local Redis; database on r820 |
| `radio.nix`, `radio-visualizer.nix` | Icecast and Liquidsoap; visualizer page. See [`radio/`](radio/) |
| `static-site.nix` | Static content for `derezzed.info` |
| `minecraft-fabric.nix` | Fabric server (option-gated). Imported by r730xd. [`minecraft-fabric.md`](minecraft-fabric.md) |
| `syncthing.nix` | Option-gated Syncthing. GUI on loopback; sync ports restricted to `networking.sshAllowedSources`. Enabled on `r730xd` as the hub. Creates `/mnt/media/syncthing/Obsidian` when `obsidianVault` is set. [`syncthing.md`](syncthing.md) |
| `grafana/` | Option-gated Grafana with provisioned dashboards and alerting |
| `media-storage.nix` | Declares the `media` group only. Imported by `servarr.nix` and `radio.nix` |

### Desktop features (navi, oryx)

Imported by `roles/desktop-node.nix` unless noted.

| Module | Provides |
|---|---|
| `audio`, `bluetooth`, `graphics`, `hyprland`, `fonts`, `desktop-portals`, `flatpak` | Desktop session: PipeWire, Bluetooth, Plasma and Hyprland with SDDM, portals, Flatpak |
| `gaming`, `gaming-performance`, `emulation`, `recomps`, `packet-tracer`, `virtualbox`, `opendeck` | Steam, GameMode, gamescope, Moonlight, GOverlay, kernel sysctl tuning; emulators and ROM-hacking tools; Gen1Recomp, Gen2Recomped and the Pokémon XD PC port (pinned release downloads with desktop entries; bring your own ROM or disc image); Packet Tracer; VirtualBox; OpenDeck for Stream Deck hardware. `hyprland` and `opendeck` are imported by `desktop-node.nix` |
| `secure-boot.nix` | Option `modules.features.secureBoot.enable` replaces GRUB with Lanzaboote (signed unified kernel images, keys in `/var/lib/sbctl`) and adds `sbctl`. On for both desktops. Procedure and recovery: [`runbooks/secure-boot.md`](runbooks/secure-boot.md) |
| `power-profiles.nix` | Option `modules.features.power-profiles.enable` turns on `power-profiles-daemon` and its desktop integration; asserts that TLP is off |
| `developer-tools`, `networking-tools`, `yubikey`, `opencode-secret` | Dev tools, network tools, YubiKey tooling, OpenCode secrets ([navi](hosts/navi.md#secrets)) |
| `usbguard.nix` | Option `modules.features.usbguard.enable`. USBGuard on `oryx` only: present devices allowed, later inserts blocked. Usage: [`USBGUARD.md`](USBGUARD.md) |
| `nas-mount.nix` | `/mnt/share` CIFS mount with the `nas-credentials` secret |
| `baloo-portal-compat.nix` | Desktop entry compatibility for Baloo. Imported by `desktop-node.nix` |
| `backup-assurance.nix`, `tailscale-health.nix`, `restic-backup.nix` | Enabled on desktops; see [Observability](#observability-modules) and [Storage and backup](#storage-and-backup) |
| `syncthing.nix` | Enabled on desktops as `aljam`. Creates `/home/aljam/Documents/Obsidian`. [`syncthing.md`](syncthing.md) |

### Monitoring and other features

| Module | Status | Provides |
|---|---|---|
| `prometheus-server.nix`, `prometheus-alerts.nix`, `prometheus/` | r730xd | Prometheus, Alertmanager, blackbox probes, 52 alert rules in 9 files under `modules/features/prometheus/rules/` |
| `loki.nix` | r730xd (`services.nixlab.loki`) | Loki log aggregation |
| `drift-monitoring.nix` | r730xd | Revision, critical-unit, listening-socket and nftables drift metrics |
| `disk-health.nix` | r730, r730xd, r820 (via `server-core`) | SMART and ZFS metrics for node-exporter; owns `smartd` on servers |
| `nix-gc/` | Added in `flake.nix` | Scheduled Nix GC with metrics |
| `host-baseline.nix` | Option-gated, enabled by `server-core` | Local audit metrics: failed units, journal size, root filesystem use, audit-log freshness, SSH hardening, privileged and identity audit events, written as a `.prom` file by a root oneshot every 15 minutes. Repaired by merged [#927](https://github.com/aljam/nixlab/pull/927), enabled on servers by merged [#928](https://github.com/aljam/nixlab/pull/928), threshold aligned by merged [#939](https://github.com/aljam/nixlab/pull/939), tested by the `host-baseline` check added by merged [#940](https://github.com/aljam/nixlab/pull/940) |
| `alert-test.nix` | Test-only | The `nixlab-alert-test` command used only by `tests/alert-delivery.nix`; no host installs it |
| `restic-replication.nix` | Orphan | No host or role imports it. Merged [#935](https://github.com/aljam/nixlab/pull/935) removed `pgadmin`. `restic-replication` is kept, repaired by merged [#929](https://github.com/aljam/nixlab/pull/929) and still disabled. Merged [#934](https://github.com/aljam/nixlab/pull/934), [#936](https://github.com/aljam/nixlab/pull/936) and [#933](https://github.com/aljam/nixlab/pull/933) removed `nix-builder`, `nix-hygiene`, `pawtunes`, `desktop-sync-monitoring`, `reboot-required`, `mail-node` and `ai-node` |

## Option reference

Only options with a stable operational meaning are listed. Defaults are those in the module source.

### `modules.features.restic-backup`

| Option | Default | Meaning |
|---|---|---|
| `enable` | `false` | Turn on local Restic jobs |
| `jobs.<name>.repository` | none (required) | Restic repository path |
| `jobs.<name>.paths` | none (required) | Paths to back up |
| `jobs.<name>.preBackupScript` | empty | Shell run before the backup (for example a database dump) |
| `jobs.<name>.schedule` | `*-*-* 03:30:00` | Backup timer |
| `jobs.<name>.randomizedDelay` | `15m` | Timer jitter |
| `jobs.<name>.keepDaily`, `keepWeekly`, `keepMonthly` | `7`, `4`, `6` | Retention |
| `jobs.<name>.prune` | `true` | Prune after the backup |
| `jobs.<name>.verifySchedule` | `Sun *-*-* 04:30:00` | `restic check` timer |
| `jobs.<name>.verifyDataSubset` | `10%` | Share of data read during verification |
| `jobs.<name>.restoreSchedule` | `*-*-01 05:30:00` | Monthly restore test |
| `jobs.<name>.requires`, `after` | `[ ]` | Extra unit ordering |
| `jobs.<name>.runtimePackages` | `[ ]` | Extra tools in the unit |

Units per job: `restic-backup-<name>`, `restic-verify-<name>`, `restic-restore-test-<name>`, each with a timer. The password is `restic-backup-password` from `secrets/backups.yaml`, owned by the `restic-backup` user and group with mode `0400`. The backup, verify and restore-test services run as `root`, which can read it. Each job writes a metric file under the node-exporter textfile directory. A backup unit whose paths are under `/home` gets `ProtectHome=read-only` instead of the shared `ProtectHome=true`. The restore test restores the newest snapshot containing the job's paths, so jobs can share a repository.

### `modules.features.postgres`

| Option | Default | Meaning |
|---|---|---|
| `enable` | `false` | |
| `listenAddress` | `null` | Address to bind besides loopback |
| `ensureDatabases` | `[ ]` | Databases to create and dump |
| `ensureUsers` | `[ ]` | Roles to create. Each has `name` and `ensureDBOwnership` (default `false`) |
| `allowedClients` | `[ ]` | List of `{ database; user; address; }`. Each generates a `hostssl ... scram-sha-256` rule and a firewall rule on 5432 |

### `modules.features.nix-gc`

| Option | Meaning |
|---|---|
| `enable` | Controlled GC. Fleet policy in `flake.nix`: keep 4 generations and 14 days; desktops 8 and 30 days |
| `schedule` | Systemd calendar (Sunday 03:00 as set in `flake.nix`) |
| `retention.generations`, `retention.age` | Retention policy |

### Observability option summary

| Option | Default |
|---|---|
| `services.nixlab.loki.listenAddress`, `retentionPeriod` | loopback address, `720h` |
| `services.nixlab.logShipping.lokiUrl`, `allowedLokiHosts` | loopback URL, `[ ]` |
| `services.nixlab.grafana.lokiUrl` | set on r730xd |
| `modules.features.disk-health.devices`, `scrapeInterval`, `smartSelfTestSchedule` | `[ ]`, `15min`, `Sun *-*-* 03:00:00` |
| `modules.features.drift-monitoring.expectedRevision`, `revisionCommand`, `criticalUnits`, `allowedTcpPorts`, `allowedUdpPorts` | empty, `nixos-version --configuration-revision`, `[ ]` |
| `modules.features.backup-assurance.backupMaxAge`, `verifyMaxAge`, `restoreTestMaxAge` | 93600, 691200, 3024000 seconds |
| `modules.features.host-baseline.journalUsageLimitBytes`, `filesystemUsageThresholdPercent` | 2 GiB (the journald `SystemMaxUse` cap), 85 |
| `networking.monitoringServer` | `r730xd` |
| `modules.features.prometheus-server.enable`, `postgresCaFile`, `enablePublicEndpointProbes`, `haproxyScrapeTarget` | `false`, `null`, `true`, `null` |
| `modules.features.node-exporter.enable`, `textfileDirectory` | `false`, `/var/lib/node-exporter/textfile` |
| `modules.features.gpuFanControl.interval`, `minDuty` | 10 seconds, 30 percent |
| `modules.features.radio.musicDir`, `crossfadeDuration` | `/mnt/media/music`, 3.0 seconds |
| `modules.features.minecraft-fabric.port`, `openFirewall`, `minimumMemory`, `maximumMemory` | 25565, `false`, `2048M`, `6144M` |
| `modules.features.libvirt.enable`, `gui.enable`, `remoteManagement.enable`, `adminUsers` | `false`, `false`, `false`, `[ ]` |

## Storage and backup

| Layer | Module | What it protects | Where it applies |
|---|---|---|---|
| Local snapshots | `sanoid.nix` | ZFS datasets `mediapool/media` and `mediapool/root`, every 15 minutes: 24 hourly, 7 daily, 4 weekly, 3 monthly | r730, r730xd (see [r730](hosts/r730.md#storage) for the dataset mismatch) |
| Scrub | `zfs-base.nix` | Sunday 02:00 | r730, r730xd |
| File backups | `restic-backup.nix` | Per job paths | r730xd (PeerTube, Matrix, Vaultwarden, Minecraft, Immich, Paperless, Syncthing, Miniflux, Uptime Kuma, Linkding), r820 (PostgreSQL), navi and oryx (`home-directories`) |
| Backup assurance | `backup-assurance.nix` | Metrics for backup, verification and restore-test age | Enabled on navi and oryx in `hosts/<host>/gaming.nix`. The Restic alerts on r730xd come from the Prometheus rules, not from this module |
| Off-host replication | `restic-replication.nix` | Would copy repositories off-host | Not enabled anywhere. Merged [#929](https://github.com/aljam/nixlab/pull/929) repaired its scripts and timer delays (defaults `15m` and `30m` instead of the invalid `*min`) and kept it disabled |
| Disk health | `disk-health.nix` | SMART and ZFS pool state | r730, r730xd, r820. SMART devices are auto-discovered (`autoDiscover = true`) |

All Restic repositories on `main` are on the host they protect ([KG-04](KNOWN-GAPS.md#kg-04-all-restic-repositories-are-local-to-the-host-they-protect)). Operational procedures are in [Backups](BACKUPS.md) and [Recovery](RECOVERY.md).

## Observability modules

The monitoring server is the host named by `networking.monitoringServer` (`r730xd`). Scrape targets are derived from `networking.fleet`. Alert definitions are YAML under `modules/features/prometheus/rules/`:

| File | Alerts |
|---|---|
| `prometheus-rules.yml` | 25 (node, systemd, Restic, SMART, public endpoints and certificates, Matrix, PostgreSQL, storage) |
| `drift-rules.yml` | 4 |
| `nix-gc-rules.yml` | 4 |
| `haproxy-rules.yml` | 5 |
| `host-baseline-rules.yml` | 4 (`FailedSystemUnits`, `JournalUsageHigh`, `AuditRecordsStale`, `SshHardeningRegression`). Metrics come from `host-baseline` on the three servers. Whether they behave on deployed hosts is not verified here |
| `deployment-freshness-rules.yml` | 2 (`DeploymentStale`, `DeploymentVeryStale`). Loaded since the fix for [KG-20](KNOWN-GAPS.md#kg-20-alerts-that-cannot-fire). The age metric exists only on `r730xd` |
| `storage-capacity-rules.yml` | 2 |
| `tailscale-rules.yml` | 1 |
| `ups-rules.yml` | 4 (`UpsOnBattery`, `UpsLowBattery`, `UpsReplaceBattery`, `UpsUnreachable`) |
| `upgrade-rollback-rules.yml` | 1 (`UpgradeCheckFailed`) |

Run-time operations are in [Monitoring](MONITORING.md) and [Runbook](RUNBOOK.md).

## Security modules and assertions

Assertions turn policy into build failures. A failed assertion blocks `nix build` of the host and therefore CI.

| Assertion | Defined in |
|---|---|
| SSH password, keyboard-interactive and root login stay off | `ssh.nix` |
| Kernel audit enabled; journal persistent | `audit-logging.nix` |
| Auto-upgrade stays on; reboot stays off | `automatic-updates.nix` |
| Substituter URLs unique, HTTPS only; keys unique | `nix-cache.nix` |
| Every SOPS secret has explicit `sopsFile`, `owner`, `group`; root-owned secrets need an allowlist entry | `sops.nix` |
| SOPS secrets owned by their expected service (`sopsExpectedOwners`) | `security-policy.nix` |
| `internalOnlyPorts` never in `proxyBackendPorts`; no duplicates in `proxyBackendPorts` | `security-policy.nix` |
| `servicesBindAddress` is not `0.0.0.0` or `::` | `security-policy.nix` |
| `recyclarr` requires `servarr` | `security-policy.nix` |
| Steam or gamescope forbidden when `roles.server.enable` | `security-policy.nix` |
| `sudo` requires a password when enabled | `security-policy.nix` |
| Every unit in `systemdHardenedServices` exists | `systemd-hardening.nix` |
| PostgreSQL: no broad `host all all` rule; remote rules are `hostssl`; port not in `proxyBackendPorts` | `postgres.nix` |
| Autobrr not bound to `0.0.0.0` | `autobrr.nix` |
| Libvirt remote management requires OpenSSH and at least one admin user | `libvirt.nix` |

The sandbox baseline applied by `systemd-hardening.nix` (all `mkDefault`): `NoNewPrivileges`, `PrivateTmp`, `ProtectHome`, `ProtectSystem=strict`, `ProtectKernelTunables`, `ProtectKernelModules`, `ProtectControlGroups`, `RestrictSUIDSGID`, `LockPersonality`, `PrivateDevices`, `ProtectClock`, `ProtectHostname`, `ProtectKernelLogs`, `ProtectProc=invisible`, `ProcSubset=pid`, `RestrictRealtime`, `UMask=0077`. A unit that needs writable paths must add `ReadWritePaths`; a unit that needs GPU access must override `PrivateDevices`.

## Usage examples

All examples are real patterns from this repository.

### Restic job (`hosts/r730xd/configuration.nix` pattern)

```nix
modules.features.restic-backup = {
  enable = true;
  jobs.vaultwarden-data = {
    paths = [ "/var/lib/vaultwarden" ];
  };
};
```

The repository path is the local one used by every job on this host. See [Storage and backup](#storage-and-backup) for its limits.

### Allow one remote PostgreSQL client (`hosts/r820/configuration.nix` pattern)

```nix
modules.features.postgres = {
  enable = true;
  ensureDatabases = [ "peertube" ];
  allowedClients = [
    { database = "peertube"; user = "peertube"; address = "${config.networking.fleet.r730xd.ip}/32"; }
  ];
};
```

The module turns this into one `hostssl peertube peertube <address>/32 scram-sha-256` rule and one firewall rule.

### Declare a service-scoped secret

```nix
sops.secrets.example-token = mkSecret {
  name = "example-token";
  sopsFile = ../../secrets/monitoring.yaml;
  owner = "example";
  group = "example";
  restartUnits = [ "example.service" ];
};
```

The helper requires every field in the signature. Root-owned secrets additionally need an entry in `roles.security.sopsAllowedRootSecrets` ([Secrets](SECRETS.md)).

### Harden a service with the shared baseline

```nix
roles.security.systemdHardenedServices = [ "inkling-inference" ];
systemd.services.inkling-inference.serviceConfig.PrivateDevices = false; # GPU access
```

Merged [#925](https://github.com/aljam/nixlab/pull/925) applied this pattern to Inkling.

## Observations

These are observations only. No change is proposed here.

| Observation | Evidence |
|---|---|
| One orphan module (`restic-replication`) and one test-only module (`alert-test`) | Import graph above |
| The comment in `roles/server-core.nix` on `host-baseline` says Prometheus scrapes only servers, so desktops do not need it. [Prometheus on `r730xd`](hosts/r730xd.md) also scrapes the desktops' node exporters over Tailscale, so desktops could publish the same metrics | `modules/roles/server-core.nix`, `modules/features/prometheus-server.nix`. Observation only: it is not clear whether desktops are intentionally excluded |
| Hard-coded addresses in module defaults | [KG-12](KNOWN-GAPS.md#kg-12-hard-coded-addresses-in-modules) |
| Host lists duplicated in modules and CI | [Flake architecture](FLAKE.md#how-to-add-things-safely) |
| Resolved: `common.nix` no longer allow-lists undeclared Icecast root secrets | `roles.security.sopsAllowedRootSecrets` |
| Two IPMI fan controllers on r730 | [r730](hosts/r730.md#hardware-control) |
| Imported-means-enabled modules cannot be turned off per host without editing the role | See [Enablement patterns](#enablement-patterns) |
| `recyclarr.nix` is imported and never enabled, and its body is incomplete | [KG-16](KNOWN-GAPS.md#kg-16-recyclarr-is-disabled-and-incomplete) |
| The `systemdHardenedServices` assertion checks `config.systemd.services`, which the same module populates from the list, so it can never fail. A misspelled unit name creates an empty hardened unit stub instead of an error | `modules/features/systemd-hardening.nix`. Open question: confirm with a deliberate typo in a scratch evaluation |
| `docs/runbooks/README.md` is a placeholder | [KG-15](KNOWN-GAPS.md#kg-15-ten-placeholder-runbooks) |

## Adding a module

1. Create `modules/features/<name>.nix`. Use `options.modules.features.<name>.enable` and `lib.mkIf` unless the module must apply to every importing host.
2. Read addresses from `networking.fleet`. Never hard-code addresses ([KG-12](KNOWN-GAPS.md#kg-12-hard-coded-addresses-in-modules)).
3. Declare secrets with `mkSecret` and a service-scoped owner. Add the secret name to `sopsExpectedOwners` when the consumer is a fixed service.
4. For network services, bind to `config.networking.servicesBindAddress`, open firewall access by source address, and add the port to `proxyBackendPorts` only when the proxy must reach it.
5. Add the unit to `roles.security.systemdHardenedServices` and relax the baseline only where required.
6. Add or update a check ([Testing and CI](TESTING-AND-CI.md)) and the documentation for the module.
7. Enable it in one host first. Run the [required validation](CONTRIBUTING.md#required-validation).
