# Infrastructure code review

Older review notes are in [`docs/archive/code-reviews/2026-12-30-pre-simplification-history.md`](archive/code-reviews/2026-12-30-pre-simplification-history.md). This file keeps the current simplification pass.

## Desktop packages (2027-01-02)

The user asked to add `terraform`, `opentofu`, `socat`, and `picard` to
both desktops, in the shared list where `azure-cli` lives.

### Findings before the edit

- `azure-cli`, `terraform`, and `opentofu` are already in
  `modules/features/developer-tools.nix`. `desktop-node` enables that
  module, so `navi` and `oryx` already install those three as system
  packages. They are not in the Home Manager package lists.
- `socat` and `picard` are not installed on either desktop.
- `nixpkgs.config.allowUnfree = true` is already set in
  `modules/roles/common.nix`. No new unfree predicate is needed.
- A second copy in Home Manager would duplicate `terraform` and
  `opentofu`.

### Applied

- Add `socat` and `picard` to `modules/features/developer-tools.nix`,
  next to the existing `azure-cli`, `opentofu`, and `terraform`. Both
  desktops already enable that module. `terraform` and `opentofu` were
  left as they are.

## Shoko, Seerr, and qBittorrent sandbox (2027-01-02)

Scope: `r730xd` only. The user approved adding these three units to the
shared sandbox after a runtime check. Ports, firewall assertions, Kanidm,
and other services stay unchanged.

### Findings before the edit

- Flake eval of `shoko` has `DynamicUser=true`, `StateDirectory=shoko`,
  and no `ProtectSystem`. The live unit already reports
  `ProtectSystem=strict` and `ProtectHome=read-only`. The flake has no
  `users.users.shoko`, so listing `shoko` in `users.groups.media.members`
  does not put the dynamic user in `media`. `/mnt/media` is mode `2775`,
  so other users can still read and traverse it. Shoko reads the anime
  library; it does not need write access there. Shoko is .NET, so
  `ProcSubset=pid` from the shared helper is the same risk already
  handled for the other .NET units.
- Flake eval of `seerr` already has `ProtectSystem=strict`,
  `ProtectHome=true`, `PrivateTmp=true`, `StateDirectory=seerr`, and
  `SupplementaryGroups=media`. The shared helper only fills settings
  Seerr leaves unset.
- Flake eval of `qbittorrent` has `ProtectSystem=full` and
  `PrivateTmp=false` at normal priority, so the helper `mkDefault` values
  would not raise them. The profile is `/var/lib/qBittorrent`. The
  `ExecStartPre` script edits `qBittorrent.conf` under that profile. The
  flake does not declare a download directory: tmpfiles only create
  `/mnt/media`, `/mnt/media/movies`, and `/mnt/media/tv`. Download paths
  come from the `*arr` clients, so the writable media path is `/mnt/media`.

### Applied

- Add `shoko`, `seerr`, and `qbittorrent` to
  `roles.security.systemdHardenedServices`.
- Keep Seerr on upstream `ProtectSystem=strict`. The helper fills
  `ProcSubset=pid` and the other unset defaults. `SupplementaryGroups=media`
  stays.
- Shoko gets `ProtectSystem=strict` from the helper. `ProcSubset=all`
  because Shoko is .NET. No `ReadWritePaths` for `/mnt/media`: Shoko reads
  that tree, and mode `2775` allows the read. The `shoko` media-group
  membership does not apply to the dynamic user.
- qBittorrent is raised to `ProtectSystem=strict` and `PrivateTmp=true`
  with `mkForce`, because upstream sets the weaker values directly.
  `ReadWritePaths` is `/var/lib/qBittorrent` and `/mnt/media`. The
  `ExecStartPre` script still edits the profile config. `UMask` stays
  `0002`.

## KISS/DRY and security pass (2027-01-02, after `#1412`)

Scope: current `main` at `0b47d535`. Do not undo `#1401` through `#1412`.
Security CI jobs, PeerTube, Vaultwarden, Matrix, SSH ranges, Cloudflare,
Tailscale, sops secrets, fish abbreviations, caches, and Urbit stay
unchanged. Minecraft stays unchanged: the crash loop is the Schizophrenia
mod, not this configuration. Verification is `nix fmt -- --ci` plus narrow
evals.

### Findings before the edit

- `#1412` left no dangling imports. `navi-desktop.nix`, `pulsemeeter.nix`,
  and `nix-alias-browser.nix` are gone, and no Nix file still imports them.
  `flake.lock` no longer contains `maunium-stickerpicker-nix`.
- Docs still describe the old layout. `docs/MODULES.md` says every desktop
  imports its own hardware module, and that desktops set GRUB graphics in
  `modules/hardware/`. `navi` now sets those GRUB modes in
  `hosts/navi/configuration.nix`. `docs/ARCHITECTURE.md` still says
  `modules/hardware/` holds settings for both desktops.
- `docs/CODE_REVIEW.md` repeats the heading
  `KISS/DRY and security pass (2027-01-01, after #1411)`.
- A scratch eval of `r820` with `definitely-missing-unit` added to
  `systemdHardenedServices` creates that unit and gives it no `ExecStart`.
  The current assertion only checks that the name exists, and this module
  creates the name, so the assertion cannot fail. Every hardened unit on
  the five hosts already has `ExecStart`.

### Applied

- Remove the duplicated `#1411` review heading.
- Point `docs/MODULES.md` and `docs/ARCHITECTURE.md` at the current
  hardware layout: `oryx` still imports `system76-laptop.nix`, and `navi`
  keeps its display and USB settings in the host file.
- Make the `systemdHardenedServices` assertion require `ExecStart`. A
  scratch eval of `r820` with `definitely-missing-unit` now fails that
  assertion. The five hosts still pass it. Runtime service behavior is
  unchanged.

### Proposed, not applied

- Sandbox Shoko only after a path review. Its nixpkgs unit sets
  `StateDirectory=shoko` and almost no other hardening, and Shoko listens
  on every interface. Port 8111 stays off the firewall and the proxy list.
- Add Seerr to the shared sandbox only after a runtime check. nixpkgs
  already sets `ProtectSystem=strict`. The shared baseline would also set
  `ProcSubset=pid`.
- Raise qBittorrent from the upstream `ProtectSystem=full` only after
  checking its download paths. The shared `mkDefault` would not override
  that upstream value.
- Leave LiveKit `7881/tcp` unchanged. Matrix behavior is out of scope.
- Leave Loki plaintext on the LAN. TLS was already declined.

## Approved follow-ups (2027-01-02)

Scope: open PR `#1412`. The user approved four follow-ups. Security CI
jobs, SSH ranges, Cloudflare, Tailscale, sops secrets, fish abbreviations,
caches, and Urbit stay unchanged. Sticker-picker and Matrix code stay
unchanged except for removing the unused flake input.

### Findings before the edit

- `maunium-stickerpicker-nix` is declared in `flake.nix` and unused.
- `modules/hardware/navi-desktop.nix` is imported only by `navi`.
  `pulsemeeter.nix` only adds one Home Manager package. `nix-alias-browser.nix`
  is an option that `desktop-node` always enables.
- Jellyfin leaves `forceEncodingConfig` at the nixpkgs default `false`.
- nginx on `r730xd` does not reverse-proxy PeerTube, Vaultwarden, or
  Matrix. Those services have their own listeners. `stickers.derezzed.info`
  is a static alias. nixpkgs already sets nginx `ProtectSystem=strict` and
  the cache, log, state, and runtime directories.
- Jellyfin's nixpkgs unit sets `PrivateDevices = mkDefault false` and
  `DeviceAllow` for `/dev/dri/renderD128`. The shared helper also sets
  `PrivateDevices` with `mkDefault`, so the two defaults would conflict.
  Upstream `ProtectSystem = true` and `ProcSubset = pid` must stay.
- nix-minecraft already hardens `minecraft-server-neoforge`, but it does
  not set `ProtectSystem`. The writable tree is `/var/lib/minecraft/neoforge`.
  The tmux socket is under `RuntimeDirectory=minecraft` (`/run/minecraft`).
- Sonarr, Radarr, Lidarr, Prowlarr, and Bazarr write their state directories
  and `/mnt/media`. Lidarr's home is `/var/lib/lidarr`. Prowlarr uses
  `StateDirectory=prowlarr`. None of these units set `ProcSubset`; the JVM
  and .NET runtimes read `/proc` files outside the pid subset.

### Applied

- Removed the unused `maunium-stickerpicker-nix` input. `nix flake lock`
  dropped that input and its nested inputs. Sticker-picker and Matrix
  modules were left unchanged.
- Folded `navi-desktop.nix` into `hosts/navi/configuration.nix`,
  `pulsemeeter.nix` into the desktop Home Manager package list, and
  `nix-alias-browser.nix` into `desktop-node`. The one-use option and the
  three files are gone.
- Set `services.jellyfin.forceEncodingConfig = true`.
- Added Jellyfin, Sonarr, Radarr, Lidarr, Prowlarr, Bazarr, Minecraft
  NeoForge, and nginx to `roles.security.systemdHardenedServices`.
  Jellyfin keeps upstream `ProtectSystem`, `ProcSubset`, and
  `/dev/dri/renderD128`, with `PrivateDevices = false` so the shared
  default does not conflict. Bazarr keeps upstream `ProtectSystem=full`
  and `ProcSubset=pid`. The other `*arr` units get `ProtectSystem=strict`,
  `ReadWritePaths` for state and `/mnt/media`, and `ProcSubset=all`.
  Minecraft gets `ProtectSystem=strict`, `ReadWritePaths` for
  `/var/lib/minecraft/neoforge`, and `ProcSubset=all`. The tmux socket
  stays under `RuntimeDirectory=minecraft`. nginx already had
  `ProtectSystem=strict` and its cache, log, state, and runtime
  directories; the shared helper does not override those. `r730xd` nginx
  does not reverse-proxy PeerTube, Vaultwarden, or Matrix.

## KISS/DRY and security pass (2027-01-01, after `#1411`)

Scope: current `main` at `40a1e6d0`. Do not undo `#1401` through `#1411`.
Security CI/CD jobs, PeerTube, Vaultwarden, Matrix, the sticker picker,
sops files, SSH ranges, Cloudflare, Tailscale routing, fish abbreviations,
binary caches, and Urbit stay unchanged. Verification is `nix fmt -- --ci`.

### Applied

- Remove four duplicated headings left in this file by earlier passes.
- Correct `docs/FLAKE.md`: the sticker-picker input stays, even though
  current Nix code does not reference it.
- Set `RuntimeDirectoryMode = "0700"` on the Urbit MCP cookie unit. The
  cookie file is already `0600`, but the default runtime directory is
  `0755`.

- Stop Sonarr, Radarr, Prowlarr, and Bazarr before their restore drills
  copy SQLite state, then start each service and wait for its unit and
  port. This matches the Lidarr drill. Each test keeps its own script.

### Left as proposals

- Do not add Minecraft, Jellyfin, nginx, or the `*arr` units to the shared
  sandbox without checking their real writable paths.

## Fish Nix abbreviations (2026-12-31)

`users/aljam/modules/core/shell.nix` already defines fish abbreviations
for the justfile: `nrs`, `nrb`, `nrt`, `nrd`, `nrbld`, `nrdiff`, `nrup`,
and `nrpr`. `home.nix` is shared by every host, including `navi` and
`oryx`. There is no `nh`. Package search is already the `ns` command.

Add abbreviations only for the remaining daily just recipes: garbage
collect, generations, format, check, and rollback. Each one expands to
the existing recipe. Do not add a release branch.
## Lidarr restore drill copy race (2026-12-31)

Security run `52990917915` failed in `lidarr-restore-drill`. The test
copied `/var/lib/lidarr-restore` while Lidarr was running, and `cp`
failed because `logs.db-wal` and `logs.db-shm` disappeared mid-copy.

The other `*arr` restore drills copy the same way, but each test owns
its own script. There is no shared helper. Stop Lidarr before the copy,
then start it again before the final API check. Leave the other drills
unchanged.

## Syncthing sandbox regression (2026-12-31, after `#1407`)

`navi` journal: `mkdir /home/aljam: permission denied`. The evaluated
unit has `ProtectHome = true` and `ReadWritePaths` that include
`/home/aljam`. systemd documents that a path under `/home` cannot be
mounted back when `ProtectHome=yes`, because `/home` is inaccessible.
`r730xd` stores Syncthing under `/mnt/media/syncthing`, so
`ProtectHome` does not hide that path.

Smallest fix: set `ProtectHome = false` on the Syncthing unit when a
writable path is under `/home`. Keep the rest of the shared sandbox and
the existing `ReadWritePaths`. Leave the other `#1407` changes alone.
Verification is `nix fmt -- --ci` plus a narrow eval of the Syncthing
unit settings.

## Approved follow-ups (2026-12-31, PR `#1407`)

The user approved proposals 1, 2, 3, and 5. Leave Tailscale
`useRoutingFeatures` unchanged. Same exclusions as the earlier pass.
Verification is `nix fmt -- --ci` plus narrow evals of the changed
firewall rules, ports, Syncthing unit, and Jellyfin start command.

1. Move qBittorrent `6881/tcp` and `6881/udp` off `allowedTCPPorts` /
   `allowedUDPPorts`. Accept those ports only from `192.168.1.0/24` and
   `100.64.0.0/10`.
2. Stop listing Kanidm-gated app ports in `proxyBackendPorts`. Add them
   to `internalOnlyPorts`. HAProxy keeps reaching nginx on `8090`.
   Seerr and Jellyfin stay on the HAProxy allow-list.
3. Add `syncthing` to the shared systemd sandbox. Keep `dataDir`,
   `configDir`, `databaseDir`, the Obsidian vault, and any folder path
   declared in Nix writable.
4. Bind Jellyfin with `LocalNetworkAddresses` in `network.xml`. Run that
   write from `ExecStartPre`, because the hardware-acceleration
   `preStart` can `exit 0` and skip a later `preStart` fragment. Keep
   loopback in the bind list so local checks still work. Keep `8096`
   reachable only from HAProxy.

## Security and KISS/DRY pass (2026-12-31, after `#1406`)

Scope: current `main` at `95175518`. Do not undo `#1401`, `#1402`, `#1405`,
or `#1406`. Security CI/CD jobs, PeerTube, Vaultwarden, Matrix, the sticker
picker, sops files, SSH ranges, and Cloudflare stay unchanged. Loki stays
plaintext, Shoko stays unbound to one address, Seerr and Urbit stay outside
Kanidm, and the Kanidm unit keeps its own hardening. Verification is
`nix fmt -- --ci`, plus a narrow eval of the new loopback assertions.

### Proven safe

- Kanidm-gated apps already listen on loopback. `sso-forward-auth.nix` sets
  the `*arr` bind addresses and Homepage `HOSTNAME`. Paperless, Miniflux,
  Linkding, Uptime Kuma, Autobrr, and Cleanuparr already assert loopback.
  Sonarr, Radarr, Prowlarr, Lidarr, Bazarr, Homepage, and qBittorrent do not.
- qBittorrent's web UI is forced to `127.0.0.1` in `ExecStartPre`. The swarm
  port 6881 stays open on purpose.
- `#1405` hardening and bind rules are still in place. No unused feature
  module turned up. No new shared abstraction is justified.
- Security docs drifted after `#1405`: `docs/NETWORKING.md` still calls
  Homepage unauthenticated, still describes Loki as open to the LAN `/24`,
  and still says public blackbox probes accept only 200.
  `docs/TESTING-AND-CI.md` repeats the blackbox claim. `docs/SECURITY.md`
  lists only the original internal-only ports.

### Plan

Add the missing loopback assertions. Correct the stale security docs.
Leave port closures, Syncthing sandboxing, and Tailscale routing as
proposals. Do not change runtime service behaviour.

## Approved gaming fold (2026-12-30, after `#1405`)

Scope: current `main` at `6526f99f`. Behavior stays identical on every host.
Security CI/CD jobs, PeerTube, Vaultwarden, Matrix, the sticker picker, sops
files, SSH ranges, and Cloudflare stay unchanged. Verification is
`nix fmt -- --ci` only.

The user approved three items:

1. Fold `hosts/oryx/gaming.nix` into `hosts/oryx/configuration.nix`. Keep
   `lib.mkForce true` on `thermald`, because `system76-laptop.nix` still
   disables it. Keep the NVIDIA shader-cache session variable. Update
   `docs/hosts/oryx.md`.
2. Merge `modules/features/gaming-performance.nix` into
   `modules/features/gaming.nix`. Keep the power-profiles assertion and
   oryx's `mkForce` GameMode commands. Drop the separate enable and import.
   Update docs that still name the old module.
3. Drop `hardware.graphics.enable32Bit` from `gaming.nix`. `graphics.nix`
   already sets it, and both modules are enabled together on the desktops.

Leave the desktop option gates, `navi-desktop.nix`, and the one-use wrappers
unchanged.

## Approved security follow-ups (2026-12-30, PR `#1405`)

The user approved five findings. Leave Seerr and Urbit outside Kanidm.

1. Probe `qb`, `miniflux`, `bookmarks`, `status`, `cleanuparr`, and
   `urbit`. Add each reachable hostname to `docs/public-endpoints.json`
   with the status the edge HEAD check actually sees.
2. Add systemd hardening only where the locked nixpkgs unit can take it.
   Kanidm already has a custom profile and leaves `ProtectSystem` unset;
   do not apply the shared profile there.
3. Loki stays plaintext. Drop the NAS address from the Loki source list.
   Keep the proxy address because desktop log shipping may arrive through
   it. TLS needs a secret or proxy and is out of scope.
4. Shoko 5.3.3 calls `ListenAnyIP` and does not read `ASPNETCORE_URLS`.
   Keep the existing closed firewall and assert port 8111 stays off
   `allowedTCPPorts`.
5. Give each public blackbox probe a module whose accepted codes come
   from that endpoint's inventory entry. Leave the Matrix client,
   federation, and RTC probes on `http_2xx`.

## KISS/DRY and security pass (2026-12-30, after `#1402`)

Scope: current `main` at `6a925629`, including `#1403` and `#1404`.
Do not undo `#1383`, `#1385`, `#1401`, `#1402`, `#1403`, or `#1404`.
Security CI/CD jobs, PeerTube, Vaultwarden, Matrix, the sticker picker,
sops files, SSH ranges, and Cloudflare stay unchanged.

### Proven safe

- `#1401`/`#1402` gating did not drop fleet or desktop hardening.
  `common.nix` still enables SSH, boot, nix-cache, audit logging,
  automatic updates, and systemd hardening. Tests that import
  `systemd-hardening` still enable it.
- No leftover unused feature module or unused flake input, besides the
  excluded sticker picker.
- Bind addresses, `openFirewall`, sudo password policy, and SOPS modes
  match the existing assertions. Minecraft `openFirewall = true` stays.
- Security docs drifted: `docs/NETWORKING.md` still lists Homepage as
  unauthenticated and the `*arr` apps as application authentication.
  `docs/AUTHENTICATION.md` and `sso-forward-auth` already use Kanidm.
  `docs/security/public-service-exposure.md` has the same stale rows.
- `modules/features/nix-cache.nix` already trusts
  `cache.lantian.pub/lantian`. KG-37, `CACHIX.md`, and the troubleshooting
  row still say that cache is missing.

### Plan

Correct those docs only. Do not add public-endpoint inventory rows, do
not add services to `systemdHardenedServices`, and do not change Loki,
Shoko, or probe status codes without approval. Run only `nix fmt -- --ci`.

## KISS/DRY flake simplification review (2026-12-30)

Scope: behavior-preserving cleanup of `aljam/nixlab` on `main`. Prefer small
deletions and role-level merges over a restructure. Security CI/CD jobs stay
unchanged. PeerTube, Vaultwarden, Matrix, the maunium sticker picker, sops
secrets, SSH source ranges, and Cloudflare proxying stay unchanged.

Review lens: security first, then KISS, then DRY (extract only when 3+ hosts
repeat a block, or when both members of an existing role already share it).

### Proven unused or duplicated

- `r820`, `r730`, and `r730xd` each import `dell-poweredge.nix` and
  `ups.nix`. All three already import `server-core.nix`. Move those two
  imports into the server role. Hosts keep UPS `enable` and `role`.
- `navi` and `oryx` both set `nix.settings.extra-sandbox-paths = [ "/dev/kvm" ]`,
  import `deploy-keychain.nix`, and set `modules.features.secureBoot.enable`.
  Both already import `desktop-node.nix`. Move those three settings there.
- `modules/features/graphics.nix` already enables SDDM, Plasma, and
  `NIXOS_OZONE_WL`. `modules/features/hyprland.nix` repeats those with
  `mkDefault`, and repeats `wl-clipboard`, `grim`, and `slurp` already
  installed by `desktop-portals.nix`. Drop the copies in the Hyprland
  module. Keep the Breeze SDDM theme there.
- `hosts/oryx/gaming.nix` repeats `nvidiaPersistenced` and
  `powerManagement.enable` already set in `system76-laptop.nix`.
- `roles.security.sopsExpectedOwners` maps `pfsense-root-ca-prometheus`,
  but no module declares that secret. The mapping is checked only when the
  secret exists, so removing the dead entry changes nothing at evaluation.
- Several `r730xd` Restic jobs set `randomizedDelay = "15m"`, which is
  already the option default. Leave the PeerTube, Matrix, and Vaultwarden
  job blocks untouched.

### Left in place on purpose

- `maunium-stickerpicker-nix` is unused by Nix code and stays.
- `restic-replication.nix` was unused. The approved follow-up deleted the
  module and its test.
- `alert-test.nix` is used by the `alert-delivery` VM test.
- `huggingface-cli.nix` and `nvidia-headless.nix` are each imported by only
  two hosts, so they stay host imports.
- Feature modules that enable on import stay as they are. Gating them is a
  later, behavior-sensitive change.

### Plan

Apply the proven items above, drop unused module arguments only in files
already being edited, update docs that would otherwise drift, and run
`nix fmt -- --ci`. Do not evaluate or build hosts in this pass.

## Approved follow-ups (2026-12-30)

The user approved three follow-ups on the same draft PR:

1. Gate the always-on-import desktop feature modules with
   `modules.features.<name>.enable` and enable them from `desktop-node`,
   so `navi` and `oryx` keep the same session, audio, gaming, NAS, and
   portal behavior. Leave common, server, Matrix, and security modules
   that enable on import unchanged.
2. Delete `restic-replication.nix` and its test. No host imports it.
   Leave `secrets/backups.yaml` untouched.
3. Default `modules.features.ups.role` to `"secondary"` and drop the
   redundant secondary lines on `r730` and `r730xd`. `r820` keeps
   `role = "primary"`.

Do not touch `maunium-stickerpicker-nix`, security CI/CD, PeerTube,
Vaultwarden, Matrix, sops files, SSH ranges, or Cloudflare.

## Home Manager KISS/DRY pass (2026-12-30)

Scope: `users/aljam` Home Manager modules, plus the NixOS package lists
that duplicate those Home Manager packages. Keep NaitreHUD, Hyprland
HDR settings, and DMS plugins. Do not do the unused-argument sweep or
the huggingface-cli / nvidia-headless moves.

Proven duplicates:

- `common.nix` already installs `jq`, `ripgrep`, `fd`, `btop`, and
  `nix-output-monitor` on every host. The same names are repeated in
  `users/aljam/modules/core/packages.nix` and `shell.nix`.
- `desktop-portals.nix` already installs `wl-clipboard`, `grim`, and
  `slurp`. `hyprland.nix` repeats them in `home.packages`.
- `apps.nix` already installs `cliphist` and `pavucontrol`.
  `hyprland.nix` repeats both.
- `gaming.nix` already installs `mangohud` and `protonup-qt`.
  `apps.nix` repeats both. Keep `stablePkgs.lutris` in `apps.nix` and
  drop the unstable `lutris` from `gaming.nix`, because the desktop
  comment says Lutris comes from stable.
- `rice-polish.nix` already installs Papirus and Bibata through
  `gtk.iconTheme.package` and `gtk.cursorTheme.package`.
  `winsur-dark.nix` repeats those two packages.
- `shell.nix` has a no-op `ssh = "ssh"` alias.

`naitre.nix` currently has one `home.packages` list and one
`services.swayidle` block. Leave NaitreHUD, HDR monitor settings, and
DMS plugins unchanged.

## huggingface-cli, nvidia-headless, and unused arguments (2026-12-30)

`modules/features/huggingface-cli.nix` and
`modules/features/nvidia-headless.nix` are already option-gated with
`lib.mkIf`. `navi` and `r730` already set
`modules.features.huggingfaceCli.enable = true`. `r730` and `r730xd`
already set `modules.features.nvidia-headless.enable = true`. No host
behavior change is required.

Remove a module function argument only when the file never references
that name after the header. Keep `...`. Leave generated
`hardware-configuration.nix` files, Matrix, PeerTube, Vaultwarden, and
the sticker picker unchanged.

## Approved remaining KISS/DRY items (2026-12-30)

The user approved eight follow-ups on the same draft PR:

1. Share the WinSur theme fetch. The two pins are the same digest.
   `winsur-dark.nix` already installs the WinSur-dark desktop theme, so
   `plasma-translucency.nix` can drop its second fetch.
2. Default Sanoid `useTemplate` and `recursive` in the module.
3. Move remaining r730xd app enables into `media-node`. Only r730xd
   imports that role. Leave Vaultwarden and PeerTube enables on the host.
4. Derive non-security workflow host lists from the flake.
5. Add a composite checkout/Nix/Cachix action for non-security jobs only.
6. Share a restore-drill helper. Leave Matrix, PeerTube, and Vaultwarden
   drills unchanged.
7. Gate `ssh`, `boot`, `nix-cache`, `audit-logging`, `automatic-updates`,
   and `systemd-hardening`, and enable them from `common`. Keep SSH
   ranges and hardening defaults unchanged. Tests that import
   `systemd-hardening` directly must enable it.
8. Archive older `docs/CODE_REVIEW.md` history.

## Post-merge KISS/DRY follow-up (2026-12-30)

Scan of `main` at `930d217a` after `#1401`. Remaining work is small.
The user approved these six items:

1. Enable UPS and upgrade-rollback from `server-core`, and enable Sanoid
   plus import Disko from `storage-node`. Every current importer already
   does this. Keep `r820` UPS `role = "primary"`, Sanoid datasets, and
   host `criticalUnits`.
2. Delete unused `prometheus-server.postgresCaFile`, the TLS Blackbox
   probe, `tls_postgres`, and the Blackbox DynamicUser override.
3. Fix docs that still describe pre-`#1401` enablement, CI host lists,
   test registration, and `updates.yml` tokens.
4. Drop duplicate GameMode `renice` and `scx-loader.enable` copies. Keep
   oryx `system76-power` overrides and `desktop-node` `scx_lavd`.
5. Remove unused `cliphist` and the two unused test fixtures.
6. Remove the pass-through `tests/lib/restore-drill.nix` wrapper and call
   `pkgs.testers.nixosTest` directly in the 15 non-excluded drills.

Leave Matrix, PeerTube, Vaultwarden, the sticker picker, sops, SSH
ranges, Cloudflare, and security CI/CD jobs unchanged.

## LibreOffice from stable nixpkgs (2026-12-30)

Scope: take the Qt LibreOffice package from the existing `nixpkgs-stable`
input (`nixos-26.11`) instead of `nixos-unstable`. Keep `libreoffice-qt`.
Do not update `flake.lock`, do not use Flatpak, and do not change CI
workflows.

### Findings

- The only install of LibreOffice is `libreoffice-qt` in
  `users/aljam/modules/desktop/apps.nix`. That list uses `with pkgs`, so
  the package currently comes from the flake's unstable `nixpkgs`.
- The same file already imports `inputs.nixpkgs-stable` as `stablePkgs`
  for `stablePkgs.lutris`. Reuse that set. Do not add a second import.
- `home-gui.nix` imports `apps.nix`. `modules/features/hyprland.nix`
  imports `home-gui.nix` when Hyprland is enabled. `desktop-node` enables
  Hyprland, and both `navi` and `oryx` import that role. The shared user
  module is the one place to change; a per-host copy would duplicate it.
- No other Nix module, Flatpak list, or host package list installs
  LibreOffice. Archive notes mention the same `apps.nix` entry.
- `docs/FLAKE.md` currently describes `nixpkgs-stable` as used for Lutris
  only. Update that row so it stays accurate.
- Security: no secrets, services, firewall ports, or listen addresses
  change. `stablePkgs` already sets `allowUnfree` for Lutris; LibreOffice
  does not need that flag.
- KISS/DRY: one attribute change plus the existing `stablePkgs` binding.
  No new module.

### Plan

Write `stablePkgs.libreoffice-qt` in `apps.nix`, update the `stablePkgs`
comment and the `nixpkgs-stable` row in `docs/FLAKE.md`. Leave hunspell
and the other desktop packages on unstable. Run only `nix fmt -- --ci`.

## CI failure on local nix-setup (2026-12-30)

`format` and `nix-check` failed on `73c5fe3e` because GitHub Actions
cannot load `./.github/actions/nix-setup` until the repository is
checked out. The same local-action pattern already works for
`free-disk-space`, which runs after `actions/checkout`.

Fix: restore `actions/checkout` as the first step in each non-security
job that uses `nix-setup`, and keep the composite action for Nix and
optional Cachix only. Preserve the original fetch-depth and
`persist-credentials: false` settings. Do not edit security workflows.
