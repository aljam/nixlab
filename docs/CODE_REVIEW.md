# Infrastructure code review

This document records the main findings from a repository-wide review and the recommended follow-up work. The initial cleanup PR intentionally keeps functional changes small: it scopes the desktop-only overlay to desktop hosts, tightens fleet-network option types, and cleans up formatting in the common role.

## Strengths

- The flake has a clear host abstraction through `mkHost`, reducing duplication across `navi`, `oryx`, `r820`, `r730`, and `r730xd`.
- Most flake inputs follow the primary `nixpkgs` input, which reduces dependency drift and closure duplication.
- Secrets are managed with SOPS, and `.sops.yaml` includes per-host age recipients.
- The repository separates hosts, roles, hardware, features, users, secrets, and tests.
- The nftables rules test and firewall isolation VM test provide a useful safety net for networking changes.
- `reverse-proxy-backends.nix` centralizes HAProxy backend access and generates firewall rules from `networking.proxyBackendPorts`.

## High-priority follow-ups

### Scope shared package sets

`flake.nix` currently creates one shared `pkgs-stable` evaluation and passes it to every host and Home Manager configuration. This is convenient, but it increases evaluation work and makes per-host overrides harder.

Recommended approach:

- Keep `nixpkgs-stable` for packages that specifically require it.
- Expose only the needed stable packages through a curated attribute set, or construct stable packages within the host that uses them.
- Avoid passing an entire second `pkgs` set through `specialArgs` unless multiple modules need it.

### Keep overlays intentional

The CachyOS kernel overlay remains global because it may be relevant to multiple machines. The `artcraft` overlay is now applied only through `desktopModules`, keeping server hosts free of a desktop-oriented overlay.

When adding future overlays, prefer host- or feature-specific modules over `commonModules` unless every host genuinely needs them.

### Add feature-module switches

Several modules under `modules/features/` enable services as soon as they are imported. For reusable modules, add an explicit option such as:

```nix
options.nixlab.<feature>.enable = lib.mkEnableOption "<feature>";

config = lib.mkIf cfg.enable {
  # service configuration
};
```

This prevents accidentally enabling a media stack, database, monitoring service, or other infrastructure component merely by importing its module.

## Medium-priority follow-ups

### Strengthen networking metadata types

`networking.fleet`, `networking.subnets`, and `networking.domains` now use stricter attribute types. Further improvement could model fleet hosts with a submodule that explicitly distinguishes optional fields such as `ip` and `zpool`.

A typed host schema would catch malformed addresses, missing IPs, or unexpected fields during evaluation rather than at deployment time.

### Test critical services

The existing firewall tests are valuable. The next highest-value tests would cover:

- PostgreSQL starts, listens only on intended addresses, and accepts local authenticated connections.
- HAProxy backend ports are reachable only from the configured proxy address.
- Prometheus can reach enabled exporters, while other LAN clients cannot.
- Critical service units are active after a minimal server-host VM boot.
- Servarr services can create and read files under the shared media group.

### Clarify PostgreSQL exposure

`postgres.nix` enables TCP listening and includes the host fleet address in `listen_addresses`. The centralized firewall rules correctly restrict backend access to the HAProxy address, but this invariant should be protected by an integration test.

Consider documenting that `servicesBindAddress` is intended for gateway-reachable services, while loopback remains the default for hosts without a fleet IP.

## Low-priority follow-ups

- Done: `modules/features/recomps.nix` now builds the desktop entries with `makeDesktopItem` next to the packages.
- Add an architecture document describing host roles, module layering, secret rotation, and the intended test strategy.
- When adding non-x86_64 hosts, centralize the supported-system list instead of repeating `system` throughout the flake.
- Keep `flake.lock` updates deliberate, especially when changing the stable NixOS branch.

## Radio playback review (2026-12-20)

Scope: `modules/features/radio.nix`, `modules/features/radio-visualizer.nix`, and
`modules/features/radio-visualizer.html` (the only host currently enabling the stack is
`r730xd`). The merged stack already has unbuffered nginx proxying, content-revisioned
artwork URLs, album metadata, and Icecast startup/listener buffers. The remaining
failure modes were:

- Toggle-based Media Session actions could resume on a duplicate pause, while async
  play promises could overwrite a newer connection's buffering state.
- Buffering could briefly report a paused notification, making Android controls
  disappear or crash.
- Asynchronous Liquidsoap metadata callbacks could overlap and mix cover, JSON, and
  recent-history updates; artwork was also hashed after renaming the shared cover.

Follow-up fix: use explicit, idempotent play/pause/stop actions with race guards,
keep buffering active in Media Session, retain Android soft-pause compatibility,
and serialize each station's metadata transaction while hashing the temporary cover
before rename. Debounced hangup/microphone toggles remain for Beats compatibility.
No secrets, host-specific settings, or deployment commands are needed.

Final audit (2026-12-21):

- Explicit Play could report playback while a suspended AudioContext was still
  silent, and a pending `play()` promise could prevent progress-based recovery.
- Equal-timestamp and queued terminal events could undo a pause or schedule a
  reconnect during an interruption.
- Asynchronous Liquidsoap callbacks could acquire the publication lock out of
  order; the hash query also did not make the shared cover path immutable.
- An automatic-resume play timeout could be suppressed by its stale-request
  guard, and immediate context-resume failures could repeatedly rebuild the
  graph. Timeout recovery now reconnects, and each connection rebuilds at most
  once; sequence high-water marks are cleared on service restart.
- Now-playing and recent history are still separate files, so a reader can
  transiently observe different generations. That low-priority consistency
  issue is left for a separate snapshot API change.

The follow-up adds bounded play/context recovery, transition-aware event
handling, ordered asynchronous metadata publication, and content-addressed
artwork paths. No secrets, host-specific settings, or deployment commands are
needed.

Follow-up audit (2026-12-22):

- Terminal media events can have equal, missing, or non-finite timestamps. Use
  the corresponding media state as a fallback, reject older finite timestamps,
  and keep transition cutoffs finite.
- Queued `playing` events must not clear a paused interruption, and a suspended
  replacement AudioContext must not be reported as playing.
- Claim each metadata sequence under the per-station lock before cover and JSON
  work, including directory setup, so a failed newer job still blocks an older
  queued job from publishing stale metadata.

Final audit findings (2026-12-22), addressed in the final patch:

- Non-terminal media events with timestamps equal to the transition cutoff could
  undo a stop or Android soft pause; timestamp-less waiting events could also
  mark a soft-paused stream as buffering.
- A suspended replacement AudioContext could leave the button and Media Session
  reporting active playback even though the stream was silent.
- Liquidsoap's `process.run` reports ordinary nonzero exits as a result rather
  than throwing, so the publisher callback must inspect its status and code.

Follow-up audit (2026-12-23):

- A context that becomes running after `play()` resolves must finish the current
  transition, including status, notification state, and any reconnect mute. A
  healthy Android soft-pause resume must wait for a running context before
  unmuting or reporting `Playing`.
- Equal-cutoff non-terminal events need a narrow media-state fallback: valid
  current events must not be discarded, while queued events after stop, pause,
  or Android soft pause must remain ignored.
- An event-first pause followed by `AbortError` must cancel context recovery;
  the soft-pause retry path remains unchanged.
- Keep the sequence high-water claim on failure. Stage now-playing and recent
  history before renaming either, restore the previous now-playing file if the
  second rename fails, and clean temporary files on every exit.

## Paperless-ngx on r730xd (2026-12-23)

Scope: add Paperless-ngx as an r730xd web service. Patterns taken from
`immich.nix`, `searxng.nix`, `sso-forward-auth.nix`, `homepage.nix`,
`restic-backup` jobs on `hosts/r730xd/configuration.nix`, and
`docs/public-endpoints.json`. Only r730xd changes.

Findings before the patch:

- Immich and SearXNG are imported and enabled in `hosts/r730xd/configuration.nix`,
  not in `media-node.nix`. Paperless should follow that placement.
- Immich uses native Kanidm OIDC, which needs a client on r820. That would
  change a second host. Paperless has no first-class Kanidm client in this
  flake; `sso-forward-auth` plus `PAPERLESS_ENABLE_HTTP_REMOTE_USER` stays on
  r730xd and matches the *arr apps.
- Paperless must bind `127.0.0.1`. Port `28981` is unused on r730xd. The app
  port stays out of `proxyBackendPorts`; HAProxy already reaches nginx on
  `8090` (`r730xd_sso`). Putting `28981` on the allow-list would skip Kanidm.
- HTTP remote-user auth trusts `Remote-User`. nginx must overwrite that header
  from oauth2-proxy and must not pass a client-supplied copy. `/api` currently
  treats *arr `X-Api-Key` as a Kanidm skip; Paperless does not use that header,
  so Paperless `/api` stays behind Kanidm and still gets `Remote-User`.
- Secrets belong in `secrets/media.yaml` (r730xd only): `paperless-admin-password`
  as `passwordFile`, and `paperless-secret-key` through a sops template /
  `environmentFile` so the key never enters the Nix store. Owners: `paperless`.
- Store data under `/mnt/media/paperless` with `0700`, matching Immich's private
  media directory rather than the shared `media` group trees.
- Enable the built-in exporter so restic can back up a consistent export next
  to the data directory, matching Immich's database dumps.
- Public hostname: `paperless.derezzed.info` (service-name style, like
  `photos` and `search`). Add a Homepage tile, the public-endpoint inventory
  entry, and the pfSense HAProxy ACL that sends that name to `r730xd_sso`.

## Radio Beats playback review (2026-12-23)

Scope: `modules/features/radio-visualizer.html` only. `radio.nix` and nginx are unchanged.

Beats Studio headphones deliver discrete Media Session `play` and `pause` actions, and
sometimes `hangup` / `togglemicrophone`. After a pause they often send `pause` again to
resume, because the controller still thinks playback is active. Chromium used to rewrite
that redundant pause into play; current Chromium delivers it as `pause`. Making
`pause`/`stop` idempotent therefore leaves the radio stuck paused on Android/Vanadium
and desktop.

Android soft-pause also keeps the `<audio>` element playing and unmuted, and reports
Media Session `playbackState` as `playing`. The UA therefore treats the next headset
press as `pause`, not `play`. Gain-node silence does not count as muted for guessed
playback state.

Fix: treat `pause`/`stop` as pause-if-playing, otherwise resume; keep `play`
idempotent; debounce media-session actions together; mute the element during Android
soft-pause and report `playbackState` from actual audible playback.

## KISS/DRY cleanup review (2026-12-23)

Scope: approved audit items plus the OpenDeck clarification. Recyclarr and
restic-replication stay out of this change. PeerTube, Vaultwarden, Matrix, and
the sticker picker stay unchanged. Security CI jobs stay unchanged.

### OpenDeck versus Stream Deck

`modules/features/streamdeck.nix` is the OpenDeck module: it installs the
`me.amankhanna.opendeck` Flatpak and udev rules so the desktop session can
reach Elgato Stream Deck USB/hidraw devices. There is no separate Elgato or
`streamdeck-ui` package. The user runs OpenDeck, so the module stays and is
renamed to `modules.features.opendeck` under the `modules.features.*`
namespace. The udev rules stay, because OpenDeck still talks to that hardware.

### Port 8090 ownership

`radio-visualizer.nix` currently puts `8090` in `networking.proxyBackendPorts`.
`sso-forward-auth.nix` only asserts that the port is already listed, even
though SSO nginx also listens on `8090` and HAProxy backend `r730xd_sso`
targets that port. Duplicate allow-list entries are refused, so only one
module can own the port. Move the allow-list entry to `sso-forward-auth`.
Keep radio reachable from HAProxy (`192.168.1.1`) on `r730xd`, where both
modules are enabled and share the nginx listener. If radio is enabled without
SSO, radio still needs to open `8090` itself.

### Shared disk-health defaults

`r820`, `r730`, and `r730xd` each import `disk-health.nix` and set the same
`enable = true; autoDiscover = true;` block. `server-core` is imported by
those three hosts only, so the shared default belongs there. Host files keep
any later override.

### Duplicate smartd enablement

`node-exporter.nix` enables `smartd` with `autodetect = true` on every host.
`disk-health.nix` enables `smartd` again on the servers. Disk-health should
own SMART daemon setup on servers. Desktops import `node-exporter` through
`desktop-node` and do not enable disk-health, so `desktop-node` must keep
`smartd` or those hosts lose coverage.

### Unused Prometheus PostgreSQL CA

Prometheus currently probes PostgreSQL with the plain `tcp_postgres` job.
`modules.features.prometheus-server.postgresCaFile` is unset on `r730xd`.
`pfsense-root-ca-prometheus` is declared and never read. The TLS job is also
incomplete: commit `#721` changed its blackbox module from `tls_postgres` to
`tcp_postgres`, and the host assignment was disabled in `#409` while the
server certificate was still self-signed. Matrix now uses a CA-signed
certificate, but this review cannot confirm the live certificate SAN, and
wiring the probe would turn on `PostgreSQLTLSVerificationFailed` and expiry
alerts. Drop the unused secret declaration. Leave `postgresCaFile` and the
TLS alert rules in place for a later, verified enablement. There is no
`sopsExpectedOwners` entry for the unused secret.

### Duplicate kdeconnect and brightnessctl

`modules/roles/desktop-node.nix` enables `programs.kdeconnect` and installs
`brightnessctl`. `modules/features/hyprland.nix` repeats both.
`users/aljam/modules/desktop/hyprland.nix` only binds brightness keys; it
does not install the package. Keep the desktop role as the owner and drop
the Hyprland module copies.

## Campus laptop tools and USBGuard review (2026-12-23)

Scope: course-lab and CLI packages already declared in the flake, plus a
USBGuard addition for `oryx`. PeerTube, Vaultwarden, Matrix, the sticker
picker, and security CI jobs stay unchanged. YubiKey support is already
present through `modules/features/yubikey.nix` on both desktops and is left
alone.

### Packages already installed

`modules/roles/desktop-node.nix` imports `networking-tools.nix` on both
`navi` and `oryx`. That module enables `programs.wireshark` with
`pkgs.wireshark` and installs `nmap`, `tcpdump`, `tshark`, `mtr`, `iperf3`,
`ipcalc`, `gns3-gui`, `gns3-server`, `ubridge`, `nftables`, `iproute2`, and
`conntrack-tools`. Servers install `tcpdump` from `server-core.nix`. The
recovery installer ISO also ships `mtr` and `tcpdump`.

`developer-tools.nix` is enabled on both desktops and already installs
`google-cloud-sdk` with `jq`, `yq`, `httpie`, `curl`, `lazygit`, `gh`,
`delta`, `tree`, `procs`, `zip`, and `p7zip`.

Course-lab virtualisation already on the desktops: Packet Tracer launcher,
VirtualBox, and libvirt with the GUI. `swaks`, `opentofu`, and `terraform`
are not declared anywhere in the repository.

`openssl` is used as a build-time helper in Kanidm, PostgreSQL, and PeerTube
units. It is not in `environment.systemPackages` or Home Manager packages, so
the `openssl` CLI is not guaranteed on a login `PATH`. `yt-dlp` is not
declared anywhere.

### Packages to add

Add `openssl` to `developer-tools.nix` so both desktops get the CLI next to
the other developer tools, without a second copy in Home Manager. Add
`yt-dlp` to `users/aljam/modules/desktop/apps.nix` next to `mpv`, because it
is a media downloader rather than a developer or networking tool. Both
desktop hosts share those modules, so `navi` receives the same two packages.

### USBGuard on oryx

`oryx` is the System76 laptop carried to campus. USBGuard is not configured
yet. Add an option-gated `modules/features/usbguard.nix` and enable it only
on `oryx`.

Safe defaults for a laptop that must not lock itself out:

- `presentDevicePolicy = "allow"` so internal hubs, webcam, Bluetooth, and
  the built-in keyboard and trackpad stay authorised at daemon start.
- `implicitPolicyTarget = "block"` so a newly plugged unknown device stays
  blocked until it is allowed.
- `IPCAllowedUsers = [ "root" "aljam" ]` so the desktop user can run the
  `usbguard` CLI without extra group setup. `aljam` is already in `wheel`.
- Leave `services.usbguard.rules` unset. Nix-managed `rules` are immutable,
  which would stop `usbguard allow-device -p` from persisting a rule. Keep
  example hub and YubiKey rules in comments and in the usage docs so the
  operator can generate a baseline with `usbguard generate-policy`.
- Skip `services.usbguard.dbus.enable` and `usbguard-notifier`. The CLI is
  enough, and the D-Bus polkit rules only grant `IPCAllowedGroups`, which
  this module does not need.

Document list, allow, block, generate-policy, declarative rules, and reboot
recovery in `docs/USBGUARD.md`.

## swaks, OpenTofu, and Terraform follow-up (2026-12-23)

The same desktop modules still lack `swaks`, `opentofu`, and `terraform`.
Add `swaks` to `networking-tools.nix` with the other protocol and packet
tools. Add `opentofu` and `terraform` to `developer-tools.nix` next to
`google-cloud-sdk`.

`terraform` is unfree in nixpkgs (BUSL-1.1). This flake already sets
`nixpkgs.config.allowUnfree = true` in `modules/roles/common.nix` for every
host, and `google-cloud-sdk` is already installed through that setting. No
new `allowUnfreePredicate` is needed. `opentofu` and `swaks` are free.
## Syncthing review (2026-12-23)

Scope: add Syncthing on `navi`, `oryx`, and `r730xd`. PeerTube, Vaultwarden,
Matrix, and the sticker picker stay unchanged. Security CI jobs stay unchanged.

Findings that shape the patch:

- Feature modules that are optional use `modules.features.<name>.enable` and
  `lib.mkIf`. Importing without enabling must stay a no-op.
- Desktops use the iptables firewall. `networking.firewall.extraInputRules` is
  ignored there, and `tests/nftables-input-rules.nix` fails a desktop that sets
  it. Source-restricted ports on desktops belong in `extraCommands`, matching
  `ssh.nix` and Sunshine in `gaming.nix`. Servers use nftables `extraInputRules`.
- SSH and Sunshine already allow only `networking.sshAllowedSources`
  (`192.168.1.0/24` and `100.64.0.0/10`). Syncthing should reuse that list
  instead of hard-coding addresses. `openDefaultPorts` would open 22000 and
  21027 to every source, so it stays off.
- The GUI default is already `127.0.0.1:8384`. Port 8384 must stay out of
  `allowedTCPPorts` and `proxyBackendPorts`. Fleet SSH sets
  `AllowTcpForwarding = false`, so a classic `ssh -L` tunnel to the `r730xd`
  GUI does not work unless that policy changes. Pairing on the hub can use
  `syncthing device-id` and `syncthing cli` over SSH. Kanidm forward-auth is
  possible later; it needs a public hostname and HAProxy work outside this
  repository, so this change keeps the GUI on loopback.
- Tailscale runs only on the desktops. `r730xd` reaches the tailnet through
  the pfSense subnet router. Global discovery, relays, and NAT-PMP stay off;
  local discovery stays on. Device addresses then need to be static
  (`tcp://…:22000`) over LAN or Tailscale.
- Desktop `lanIp` values sit on `networking.subnets.nas`, which the docs
  describe as isolated from `192.168.1.0/24`. The firewall rule follows the
  SSH source list as requested. Direct desktop-to-desktop sync on the NAS
  subnet is an open question; Tailscale is the documented path.
- `overrideDevices` and `overrideFolders` default to true in NixOS and would
  delete GUI-added peers on restart. Keep both false until device IDs are
  recorded, and leave them as module options for later declarative pairing.
- Desktop Syncthing as `aljam` with `dataDir = "/home/aljam"` is already
  covered by the existing `/home` Restic job. `r730xd` should store hub data
  under `/mnt/media/syncthing` (same dataset convention as Immich) and add
  that path to `restic-backup`.
- Do not add `syncthing.service` to `roles.security.systemdHardenedServices`.
  The NixOS unit already sandboxes the daemon; the shared baseline sets
  `ProtectHome`, which would hide `/home/aljam` on the desktops.

## Paperless tmpfiles directories (2026-12-23)

Scope: `modules/features/paperless.nix` on `r730xd` after `#1319`. Deploy
failed in `paperless-scheduler-pre-start` because
`PAPERLESS_CONSUMPTION_DIR` (`/mnt/media/paperless/consume`) and
`PAPERLESS_MEDIA_ROOT` (`/mnt/media/paperless/media`) did not exist.
Security CI jobs stay unchanged.

Findings before the patch:

- The feature module creates only the parent `${dataDir}` with
  `0700 paperless paperless`. Paperless still needs `consume`, `media`,
  and, with `exporter.enable = true`, `export`.
- NixOS `services.paperless` defaults those paths to
  `${dataDir}/consume`, `${dataDir}/media`, and `${dataDir}/export`.
  The upstream module also declares tmpfiles for data, media, consume,
  and index, and a separate exporter rule. Those upstream directory
  rules omit `0700`, so this module should own the private modes.
- Keep the parent rule and add matching `0700` rules for the three
  subdirectories, using `config.services.paperless.consumptionDir`,
  `mediaDir`, and `exporter.directory` so the paths stay aligned with
  the service options. Do not open ports, change secrets, or touch
  other hosts.

## Paperless `/api` Remote-User and superuser (2026-12-23)

Scope: `modules/features/sso-forward-auth.nix` and
`modules/features/paperless.nix` on `r730xd`. After Kanidm sign-in,
`GET https://paperless.derezzed.info/api/ui_settings/` returned 403.
Security CI jobs stay unchanged.

Findings before the patch:

- `services.oauth2-proxy.nginx` attaches `auth_request` to `location /`
  only. The Paperless-specific `location /api` set `Remote-User` from
  `$upstream_http_x_auth_request_preferred_username` without running
  `auth_request`, so that variable was empty and Paperless received an
  empty `Remote-User`.
- Paperless does not use the *arr `X-Api-Key` bypass. Keeping
  `name != "paperless"` on the *arr `/api` block lets Paperless `/api`
  fall through to `location /`, which already runs Kanidm `auth_request`
  and overwrites `Remote-User` from the preferred username.
- `PAPERLESS_ENABLE_HTTP_REMOTE_USER` auto-provisions the Kanidm name.
  Without `PAPERLESS_ADMIN_USER = "aljam"`, that account is a regular
  user with no permissions, and the passwordFile superuser stays
  `admin`. Set the Kanidm username as the Paperless superuser so
  `manage_superuser` grants `aljam` full access.

## P40 llama.cpp helper and feature enable gates (2026-12-23)

Scope: extract the duplicated P40 CUDA 12.9 `llama-cpp` override, and
option-gate remaining imported-means-enabled feature modules. PeerTube,
Vaultwarden, Matrix, the sticker picker, encrypted SOPS files, and
security CI jobs stay unchanged. Host behaviour stays the same by setting
`enable = true` wherever those modules are imported today.

### Shared P40 CUDA 12.9 package

`inkling-inference.nix` and `nemochonk-inference.nix` repeat the same
override: `inputs.llama-cpp` CUDA package, `cudaPackages_12_9`, empty
web UI, `cuda_nvml_dev`, and `-DCMAKE_CUDA_ARCHITECTURES=61`. The only
package difference is the empty-web UI derivation name
(`inkling-cpp-empty-webui` vs `nemochonk-cpp-empty-webui`). Put the
override in `modules/features/p40-llama-cpp.nix` and keep that name as a
parameter so the resulting packages stay identical. `qwen-inference.nix`
uses nixpkgs `llama-cpp` with a smaller override and stays separate.

### Enable-gate audit

Already gated, including `log-agent.nix` (`services.nixlab.logShipping`)
and `loki.nix` (`services.nixlab.loki`). Leave those namespaces: hosts
and tests already set them.

Leave core and role baseline unconditional: `sops.nix`, `ssh.nix`,
`networking-options.nix`, `security-policy.nix`, `host-baseline.nix`,
`boot.nix`, `nix-cache.nix`, `audit-logging.nix`,
`automatic-updates.nix`, `systemd-hardening.nix`, `reliability.nix`.
Leave desktop-session modules imported by `desktop-node` (`audio`,
`bluetooth`, `graphics`, `hyprland`, `fonts`, `desktop-portals`,
`flatpak`, `gaming`, `emulation`, `nas-mount`, `networking-tools`,
`baloo-portal-compat`) as desktop-role baseline. Leave
`pfsense-root-ca.nix` with Matrix, and `media-storage.nix` as a group
declaration.

Gate these imported-means-enabled modules with
`modules.features.<name>.enable` and `lib.mkIf`:

- `grafana` (keep `services.nixlab.grafana.*` datasource options)
- `autobrr`
- `prometheus-server` (add `enable` beside the existing options;
  `tests/monitoring-coverage.nix` already reads this flag). That check
  was previously vacuous because the option did not exist. With
  `enable = true` on r730xd it now runs. Drop the
  `CriticalServiceFailed` / `criticalUnits` requirement: KG-20 already
  records that r730xd leaves `drift-monitoring.criticalUnits` empty,
  and filling that list would change host behaviour.
- `prometheus-alerts`
- `node-exporter` (add `enable` beside `textfileDirectory`;
  `tests/backup-assurance.nix` and `restic-replication.nix` already
  read this flag)
- `urbit`
- `nvidia-headless`
- `zfs-base`
- `reverse-proxy-backends`
- `libvirt` (add a top-level `enable`; keep `gui` and
  `remoteManagement`)

Set `enable = true` on current importers: `media-node` (grafana,
autobrr), `server-core` (node-exporter, reverse-proxy-backends),
`desktop-node` (node-exporter, libvirt), `storage-node` (zfs-base),
`r730`/`r730xd` (nvidia-headless), `r730xd` (prometheus-server,
prometheus-alerts, urbit), `r820` (libvirt), and every NixOS test that
imports those modules and expects the service to run.
## Flake-wide KISS/DRY/security review (2026-12-23)

Scope: entire flake after `#1313`–`#1321`. PeerTube, Vaultwarden, Matrix,
the sticker picker, Cloudflare proxying, SSH source ranges, encrypted
SOPS files, and security CI jobs stay unchanged. Safe, behavior-preserving
cleanups and unambiguous policy gaps go in the follow-up patch. Higher-risk
items stay listed here for approval.

### Already in good shape

- `mkHost` plus `commonModules` already share SOPS, Home Manager, deploy
  user, and nix-gc across every host.
- The four llama.cpp inference wrappers already share `llama-inference.nix`.
  Remaining duplication is the P40 CUDA 12.9 package override in
  `inkling-inference.nix` and `nemochonk-inference.nix`.
- Paperless, Immich, SearXNG, Syncthing GUI, Icecast, Autobrr, and the
  SSO-protected *arr apps bind loopback. Vaultwarden, Grafana, Forgejo,
  Kanidm, Matrix, and Prometheus bind `servicesBindAddress`.
- Recyclarr, Paperless, Syncthing, and USBGuard declare SOPS owners, modes,
  and restart units (USBGuard has no secrets). Paperless and Recyclarr
  expected owners are already in `security-policy.nix`.
- `docs/public-endpoints.json` includes Paperless. Stickers and the apex
  static site remain documented as inventory open questions.

### Safe simplifications applied after this review

- Default Restic job `repository` to `/var/lib/restic-backup/repo` and drop
  the repeated assignment on desktop, PostgreSQL, and r730xd jobs. r820
  Forgejo and Kanidm jobs keep their dedicated repositories.
- Move desktop-only Baloo, OpenDeck, and nix-alias-browser wiring out of
  `flake.nix` `desktopModules` into `desktop-node.nix`. Drop the duplicate
  Hyprland import (`desktop-node` already imports it). Keep flake-input
  wiring (overlays, Plasma Manager, Flatpak, NUR, AppImage) in the flake.
- Complete llama.cpp `Conflicts=` so Qwen, Inkling, and NemoChonk cannot
  run together. Current enablement (NemoChonk only) is unchanged.
- Map remaining known SOPS consumers in `sopsExpectedOwners`, including
  `sonarr_api_key`.
- Add loopback-only service ports that are not already in
  `proxyBackendPorts` to `internalOnlyPorts`.
- Drop unused module arguments.

### Findings that need approval before changing

1. Bind Jellyfin, Seerr, and Shoko to an explicit address. Servarr enables
   them without a listen address, so they likely follow upstream defaults
   on all interfaces. The HAProxy firewall still limits who can connect.
2. LiveKit publishes `7881/tcp` and the UDP media range on all addresses
   (`matrix-rtc.nix`). WebRTC needs those ports; restricting the bind is a
   behavior change.
3. Loki listens on the r730xd LAN address with `auth_enabled = false`.
   Fleet sources are firewalled, but any allowed client can read or write
   logs.
4. `opencode-secret.nix` passes the Urbit ship code to curl through
   command substitution, so the secret is briefly visible in argv.
5. `docs/public-endpoints.json` still omits `stickers.derezzed.info` and
   the apex static site. Adding them changes edge-security and Blackbox
   probes.
6. Every Restic repository is local to the host it protects.
   `restic-replication.nix` is imported by no host. `r730` has no Restic
   jobs, and `secrets/backups.yaml` is not approved for that host.
7. Extract a shared P40 CUDA package helper for Inkling and NemoChonk.
   The wrappers already share the service module.
8. Option-gate imported-means-enabled modules (`grafana`, `matrix-synapse`,
   `autobrr`, `prometheus-server`, and similar). That is a larger API
   change.
9. Add Paperless, Immich, SearXNG, and Syncthing to
   `systemdHardenedServices` only after confirming the units still start.
10. Node-exporter does not set an explicit listen address. Prometheus
    scrape rules still restrict who can reach port 9100.
## Paperless superuser SPN (2026-12-23)

Scope: `modules/features/paperless.nix` and `docs/runbooks/paperless.md`
on `r730xd`. After Kanidm sign-in, Paperless still treats the signed-in
account as a regular user. Security CI jobs stay unchanged.

Findings before the patch:

- `sso-forward-auth.nix` copies oauth2-proxy
  `X-Auth-Request-Preferred-Username` into `Remote-User`. Kanidm sends
  that claim as an SPN (`aljam@auth.derezzed.info`), matching the
  Grafana OIDC username already documented in `docs/runbooks/sso.md`.
- `PAPERLESS_ADMIN_USER` is still `"aljam"`. Paperless
  `manage_superuser` then promotes a different account from the one
  `Remote-User` names, so the Kanidm session never receives superuser
  rights.
- Set `PAPERLESS_ADMIN_USER` to
  `"aljam@auth.${config.networking.myDomain}"` so the passwordFile
  admin matches the header. Update the module comment and the runbook
  superuser name to the same SPN. Do not open ports, change secrets,
  or touch other hosts.

## UPS and HAProxy Prometheus alerts (2026-12-24)

Scope: `modules/features/prometheus/rules/ups-rules.yml` and
`modules/features/prometheus/rules/haproxy-rules.yml`. `modules/features/ups.nix`
stays unchanged so `ignorelb` and the runtime/charge overrides keep driving
NUT shutdowns. PeerTube, Vaultwarden, Matrix, the sticker picker, sops
secrets, `servarr.nix`, and security CI jobs stay unchanged. No host
behaviour besides these alert expressions changes. `tests/haproxy-observability.nix`
was already removed in `#937`; no remaining test asserts these rule labels.

### UpsLowBattery

Live check on r820: `upsc ups@127.0.0.1 ups.status` returns `OL LB` while
the UPS is on mains with a healthy battery. That is expected with
`ignorelb` and `override.battery.runtime.low = 600` in `ups.nix`: the
driver sets `LB` from the runtime/charge overrides even when the UPS is
online. The current alert is `network_ups_tools_ups_status{flag="LB"} == 1`
with no `for:` duration, so it fires as a critical false positive on
healthy mains power.

NUT forced shutdown requires `OB` and `LB` together. The alert should
match that: fire only when both flags are 1, with `for: 1m`. Do not
change the driver overrides.

### HAProxy rules versus pfSense promex

pfSense exposes HAProxy's built-in Prometheus exporter. Live
`haproxy_server_status` series use labels `proxy`, `server`, and `state`
(`DOWN`, `UP`, `MAINT`, `DRAIN`, `NOLB`). Backend `be_icecast_ipvANY`
server `icecast` reports `state="DOWN"` because health checks are
disabled; `haproxy_server_check_status` is omitted for that server.

Promex uses `proxy` for frontend and backend names. It does not export
`frontend` or `backend` labels. Status metrics use `state`, not `status`.
Health-check `state` values are HAProxy check results (`L4OK`, `L7OK`,
`L7STS`, `L4CON`, …), never `FAIL`.

Current mismatches:

- `HAProxyBackendDown` matches every `state="DOWN"` server, including
  Icecast, and annotates `{{ $labels.backend }}`, which is empty.
- `HAProxyHealthCheckFailed` uses `status="FAIL"` and
  `{{ $labels.backend }}`, so it cannot fire and would render a blank
  backend name.
- `HAProxyHigh5xxRate` groups by `frontend` and annotates
  `{{ $labels.frontend }}`. The metric exists; the label is `proxy`.
- `HAProxyConnectionErrors` reads `haproxy_frontend_connection_errors_total`
  grouped by `frontend`. Promex has no frontend connection-errors
  counter. Connection errors are `haproxy_backend_connection_errors_total`
  and `haproxy_server_connection_errors_total`, labelled `proxy`.
- `HAProxyQueueBacklog` reads `haproxy_backend_queue_current` and
  annotates `{{ $labels.backend }}`. Promex exports
  `haproxy_backend_current_queue` with label `proxy`.

Fix: exclude `be_icecast_ipvANY` from `HAProxyBackendDown` with a short
comment; switch annotations and aggregations to `proxy`; match failed
check `state` values; point the connection-error and queue alerts at the
metrics promex actually exports.

## UPS low-battery runtime threshold (2026-12-24)

Scope: lower `modules.features.ups.lowBattery.runtimeSeconds` from `600`
to `300`, and update the matching 10-minute / 600s wording in
`modules/features/prometheus/rules/ups-rules.yml` and
`docs/runbooks/ups.md`. PeerTube, Vaultwarden, Matrix, the sticker
picker, sops secrets, `servarr.nix`, and security CI jobs stay
unchanged. No tests assert `600` or `runtimeSeconds`.

### Live status

`upsc` on r820 currently reports `battery.charge: 100`,
`battery.runtime: 480`, `battery.runtime.low: 600`, `ups.status: OL LB`.
With `ignorelb`, the driver sets `LB` whenever estimated runtime is
below `override.battery.runtime.low`. Because `480 < 600`, NUT keeps
`LB` set even on healthy mains. Forced shutdown still needs `OB` and
`LB` together, but a brief power blip would then look like a low
battery immediately and start the shutdown path.

### Threshold

`offDelay` is 120 s and `HOSTSYNC` is 15 s. Five minutes (300 s) still
covers a clean shutdown of r730, r730xd, and r820, and sits below the
current 480 s runtime estimate so `ups.status` can return to `OL`.
Charge low stays at 30 %. The driver override is applied only on the
primary (r820); r730 and r730xd remain secondaries and pick up the new
threshold through FSD from r820.

### Docs and alerts

`UpsOnBattery` still describes the shutdown trigger in prose, so its
"ten minutes" wording must follow the option default. The runbook
shutdown sequence, rationale, and brief mains-pull check all cite
`600` / 10 minutes and must match. Do not change alert expressions,
`ignorelb`, charge percent, `offdelay`, or `ondelay`.

## Approved KISS/DRY/security follow-up (2026-12-24)

Scope: four approved audit items. PeerTube, Vaultwarden, Matrix, the
sticker picker vhost, sops secrets, and security CI jobs stay unchanged.

### Autobrr Kanidm SPN

`sso-forward-auth.nix` copies oauth2-proxy
`X-Auth-Request-Preferred-Username` into `X-Forwarded-User`. Kanidm
sends that claim as an SPN (`aljam@auth.derezzed.info`) because the
`oauth2_proxy` client does not set `preferShortUsername`. Autobrr
`authTrustedUser` is still `"aljam"` and matches exactly, so a
successful Kanidm sign-in gets 403. Set `authTrustedUser` to
`"aljam@auth.${config.networking.myDomain}"`. No test asserts the old
short name.

### nginx port 80 bind on r730xd

Immich, SearXNG, and the stickers vhost inherit NixOS nginx
`defaultListenAddresses`, which is `0.0.0.0` on r730xd. HAProxy reaches
port 80 at `servicesBindAddress`. Nothing on the host curls
`127.0.0.1:80`; Blackbox probes the public HTTPS names. Set
`services.nginx.defaultListenAddresses` to
`[ config.networking.servicesBindAddress ]` in
`hosts/r730xd/configuration.nix`. Leave the stickers vhost itself
unchanged; it keeps working through the new default listen. SSO, radio,
and the static site already set explicit listen addresses.

### Steam firewall restriction

`modules/features/gaming.nix` sets Steam `remotePlay`,
`dedicatedServer`, and `localNetworkGameTransfers` `openFirewall` to
true, which opens those ports to every source, including on the campus
laptop. Sunshine in the same file already keeps `openFirewall = false`
and allows only `networking.sshAllowedSources`. Turn the three Steam
flags off and add the same source-restricted iptables rules for the
ports nixpkgs would have opened: TCP 27015, 27036, 27037, 27040 and UDP
10400, 10401, 27015, 27031-27036.

### Monitoring systemdHardenedServices

`modules/roles/common.nix` lists `grafana`, `loki`, `prometheus`, and
`prometheus-blackbox-exporter` on every host. Loki and Prometheus
already add themselves when enabled. Grafana does not. Drop the common
list and add `"grafana"` in `modules/features/grafana/default.nix`.
`prometheus-blackbox-exporter` is already listed in
`prometheus-server.nix`.

## Gaming, recomp, and ROM-hacking tools (2026-12-24)

Scope: update and add approved desktop packages in
`modules/features/recomps.nix`, `modules/features/emulation.nix`, and
`modules/features/gaming.nix`. `shipwright` and `2ship2harkinian` stay
out. PeerTube, Vaultwarden, Matrix, the sticker picker, sops secrets,
and security CI jobs stay unchanged. `emulation.nix` and `gaming.nix`
are imported-means-enabled desktop-role baseline, so both `navi` and
`oryx` receive the new nixpkgs packages. `recomps.nix` stays
option-gated; enable Gen2Recomped next to Gen1Recomp and the Pokémon XD
port in `desktop-node.nix`.

### Recomps

Pinned nixpkgs is `39b5f66b5e5b20ccd09f8bb68dfb44126068fe94`. Release
files were fetched and hashed with `nix store prefetch-file`.

- Pokémon XD PC: latest stable is `v0.9.19`. The Linux tarball still
  unpacks to `Pokemon XD PC <version> - Linux` with `game/`,
  `Pokemon XD Launcher.sh`, and `game/icon.png`. ELF `NEEDED` entries
  stay within the current `autoPatchelf` library set. Bump version and
  hash only.
- Gen1Recomp: latest stable is `v0.4.20`. The `.love` asset is still
  published, so keep the existing LÖVE wrapper and bump version and
  hash.
- Gen2Recomped: upstream is `UNDERdecoded/Gen2Recomped`. Latest stable
  is `v0.8.81`. The release publishes `Gen2Recomped-0.8.81.love`, which
  runs with LÖVE 11.5, matching the Gen1Recomp package. The Linux zip
  is an AppImage and is not needed. The `.love` asks for the user's own
  cartridge dump at runtime and ships no ROM. Package it with the same
  option, fetchurl, desktop entry, and `makeWrapper` pattern as
  Gen1Recomp. Gen2 engine files are source-available and restrict
  redistribution; note that in the pull request. The generic `.love`
  omits the optional Discord native library from the Linux payload.

### Emulation and ROM-hacking tools

Verified in the pinned nixpkgs with `allowUnfree = true` already set in
`common.nix` and `flake.nix`:

- `armips` 0.11.0, MIT
- `xdelta` 3.3.0, Apache-2.0 (`xdelta3` is the program name)
- `ghidra` 12.2, Apache-2.0, not unfree. Prefer `ghidra` over
  `ghidra-bin`; both evaluate.
- `mame-tools` resolves to the `mame` `tools` output, which installs
  `chdman`

`duckstation` is a throwing alias in this pin: removed on 2026-03-14
after an upstream request. Skip it. Do not package the AppImage here.

### Gaming clients

- `moonlight-qt` 6.2.0, GPL-3.0-or-later. `moonlight` is a different
  package; use `moonlight-qt`.
- `goverlay` 2.0, GPL-3.0-or-later

No new services, firewall ports, or secrets.
## Shell, SSH, and desktop productivity tools (2026-12-24)

Scope: add Atuin, Starship, tmux, SSH client multiplexing and keepalives,
Anki, and Xournal++ for `aljam`. Skip Zathura; `pdfcraft` is already in
`users/aljam/modules/desktop/apps.nix`. PeerTube, Vaultwarden, Matrix,
the sticker picker, sops secrets, and security CI jobs stay unchanged.

### Placement

`users/aljam/home.nix` is imported on every host, including `r730`,
`r730xd`, and `r820`. `users/aljam/home-gui.nix` is imported only on
`navi` and `oryx` through `modules/features/hyprland.nix`. Shell tools
belong in `users/aljam/modules/core/shell.nix`. Desktop apps belong in
`apps.nix`. `packages.nix` is the wrong place for tmux: `programs.tmux`
already installs the package and writes the config.

The recovery installer ISO already ships `tmux` as a system package.
That image does not import Home Manager, so enabling `programs.tmux`
for `aljam` does not change the ISO.

### Existing shell and prompt

`shell.nix` enables Fish, fzf, zoxide, and direnv. There is no custom
`fish_prompt` and no Starship or Atuin config. The only Fish assertion
forbids Bash-style `SSH_AUTH_SOCK=` assignments in
`programs.fish.interactiveShellInit`. Starship and Atuin Home Manager
integrations source their own init scripts and do not add that pattern.

Home Manager's locked fzf module warns when fzf and Atuin both claim
Ctrl-R. Yield Ctrl-R to Atuin with `programs.fzf.historyWidget.command = ""`
and keep fzf on Ctrl-T and Alt-C.

Atuin defaults `auto_sync` and `update_check` to true. Set both to
false so history stays local and Atuin makes no update or sync calls.
Leave the Atuin daemon off.

Starship's `direnv` module is disabled by default. Enable it next to
git, `nix_shell`, command duration, and the exit-status character.
Nerd Fonts are already installed on the desktops; keep Starship symbols
plain so server TTYs stay readable.

### SSH client

`users/aljam/modules/core/ssh-agent.nix` already sets
`programs.ssh.enableDefaultConfig = false` and writes
`programs.ssh.settings`, which is the current Home Manager API.
`matchBlocks` is unused. Fleet aliases already exist for `r820`,
`r730`, `r730xd`, `navi`, `oryx`, and `brayd`, with addresses taken
from `networking.fleet` where those hosts have fleet IPs. Do not add a
second alias set.

`modules/features/ssh.nix` is the server daemon: keys only, forwarding
off, fail2ban. Client `ControlMaster` uses a local Unix socket and does
not need TCP forwarding.

Add multiplexing and keepalives on `settings."*"` with upstream
directive names: `ControlMaster`, `ControlPath`, `ControlPersist`,
`ServerAliveInterval`, and `ServerAliveCountMax`. Use
`ControlPath = "~/.ssh/cm-%C"` so the socket name stays short.

Existing host blocks still use camelCase keys such as `identityFile`.
OpenSSH treats directive names as case-insensitive. Leave those blocks
unchanged.

### Tests

No flake check asserts Fish packages, Starship, Atuin, tmux, Anki,
Xournal++, or the SSH client aliases. The `shell.nix` Fish assertion
still holds if the new integrations stay free of `SSH_AUTH_SOCK=`.

## School and utility tools (2026-12-24)

Scope: add approved desktop packages `qalculate-gtk`, `dnsutils`,
`whois`, and `azure-cli`. Skip `obs-studio`, `btop`, and `awscli2`.
PeerTube, Vaultwarden, Matrix, the sticker picker, sops secrets, and
security CI jobs stay unchanged. `desktop-node.nix` imports
`networking-tools.nix` and enables `developer-tools` on both `navi`
and `oryx`. `users/aljam/modules/desktop/apps.nix` is imported only
through `home-gui.nix` on those same desktops.

### Already present

- `obs-studio` is enabled in `users/aljam/modules/desktop/obs.nix`.
- `btop` is in `modules/roles/common.nix` on every host and again in
  `users/aljam/modules/core/shell.nix`.
- `htop` is in `common.nix`.
- `ncdu` is already in `users/aljam/modules/core/shell.nix`. That
  module is imported by `users/aljam/home.nix` on every host, so a
  second copy in `developer-tools.nix` would duplicate it.
- `dnsutils` is on the recovery installer ISO only
  (`modules/installer/default.nix`). Host, desktop, and user configs
  do not install `dig`, `whois`, `qalculate-gtk`, `azure-cli`, or
  `awscli2`.
- `google-cloud-sdk`, `opentofu`, and `terraform` are already in
  `developer-tools.nix`.

### Packages to add

Pinned nixpkgs is `23bf3288d87fd6d46b0f2ef6e7050b770839f5d6`. Each
attribute below evaluates with no alias warning:

- `qalculate-gtk` 5.13.0, GPL-2.0-or-later. Add to `apps.nix` next to
  the other desktop GUI apps.
- `dnsutils` resolves to `bind.dnsutils` (`bind-9.20.31`, MPL-2.0)
  through a silent `all-packages.nix` alias, matching the installer
  ISO. Prefer `dnsutils` over `bind.dnsutils` for that existing
  spelling. Add it with `whois` 5.6.6 (GPL-2.0-or-later) to
  `networking-tools.nix`.
- `azure-cli` 2.93.0, MIT, not unfree. Add to `developer-tools.nix`
  next to `google-cloud-sdk`, `opentofu`, and `terraform`.

No new services, firewall ports, or secrets.

## Miniflux, Uptime Kuma, and math devShell (2026-12-25)

Scope: add Miniflux and Uptime Kuma on `r730xd`, plus a flake `math`
devShell. Stirling-PDF, RomM, and Karakeep stay out. PeerTube,
Vaultwarden, Matrix, the sticker picker, sops secret files, and
security CI jobs stay unchanged. Only `r730xd` host behaviour changes.

Findings before the patch:

- `hosts/r730xd/default.nix` does not exist. The host entry point is
  `hosts/r730xd/configuration.nix`. Paperless, SearXNG, Immich, and
  Syncthing are imported and enabled there, not in `media-node.nix`.
  Miniflux and Uptime Kuma should follow that placement.
- `r730xd` does not import `modules/features/postgres.nix`. PeerTube
  and Matrix use PostgreSQL on `r820`. Immich already starts a local
  PostgreSQL through the NixOS Immich module. Miniflux
  `createDatabaseLocally = true` adds a `miniflux` database on that
  same local instance and connects over the Unix socket, matching
  Immich's local-database convention rather than `r820`.
- Paperless is the closest SSO pattern: loopback bind, port in
  `networking.internalOnlyPorts`, not in `proxyBackendPorts`, and an
  assertion that `sso-forward-auth.upstreams` matches. Homepage also
  sits behind SSO, but it still lists `8082` in `proxyBackendPorts`;
  `ssoProtectedPorts` then keeps HAProxy off that port. Grafana is
  different: it binds `servicesBindAddress`, opens `3000` to HAProxy,
  and uses native Kanidm OIDC. Neither Miniflux nor Uptime Kuma has a
  Kanidm client in this flake, and adding one would change `r820`.
  Miniflux should follow Paperless: Kanidm forward auth, loopback
  only, app port never on the HAProxy allow-list. Uptime Kuma is a
  monitoring/admin UI like Homepage: list `3001` in
  `proxyBackendPorts` the way Homepage lists `8082`, bind loopback,
  and put `status` in `sso-forward-auth.upstreams` so
  `ssoProtectedPorts` still keeps HAProxy off `3001`.
- `sso-forward-auth.nix` currently gives every upstream except the
  portal, `qb`, `autobrr`, and `paperless` an `/api` location that
  skips Kanidm when `X-Api-Key` is present. Miniflux and Uptime Kuma
  do not use that *arr header, so their names must join the Paperless
  exclusion or `/api` would skip sign-in.
- Allocated `r730xd` ports include 80, 3000, 5055, 5432, 6379, 6767,
  7474, 7878, 8000, 8008, 8080 (qBittorrent), 8081, 8082, 8083, 8090,
  8096, 8099, 8181, 8222, 8384, 8686, 8989, 9000, 9090, 9093, 9100,
  9115, 9696, 2283, and 28981. Miniflux defaults to `localhost:8080`,
  which collides with qBittorrent. Use `127.0.0.1:8085`. Uptime Kuma
  already defaults to `127.0.0.1:3001`, which is unused on the host
  (`3001` appears only in the Grafana restore-drill VM).
- Native `services.miniflux` requires `adminCredentialsFile` when
  `CREATE_ADMIN` is on (the default). The file is a systemd
  EnvironmentFile with `ADMIN_USERNAME` and `ADMIN_PASSWORD` (password
  length >= 6). The NixOS unit uses `DynamicUser`, which would leave
  no static `miniflux` user for a SOPS owner. Follow the Blackbox
  exporter pattern: declare a system user, force `DynamicUser = false`,
  and own the secret as `miniflux`. Keep the password out of the Nix
  store with a sops template, matching Paperless. Put the key in
  existing `secrets/media.yaml` (`r730xd` only). Do not commit secret
  values; evaluation only needs the existing sops file path.
- Uptime Kuma needs no SOPS secret. The first visit creates the local
  admin account. Default SQLite under `/var/lib/uptime-kuma` is enough.
- Homepage `General` already lists Paperless; add Miniflux there.
  Homepage `Monitoring` already lists Grafana; add Uptime Kuma there.
- Public hostnames should follow service-name style:
  `miniflux.derezzed.info` and `status.derezzed.info`. HAProxy must
  send both names to the existing `r730xd_sso` backend (`8090`), not
  to `8085` or `3001`. Leave `docs/public-endpoints.json` unchanged
  until those HAProxy ACLs exist, so edge-security probes do not fail
  on names that are not live yet.
- `flake.nix` currently exports no `devShells`. Add
  `devShells.x86_64-linux.math` with Python 3, numpy, scipy, pandas,
  matplotlib, and jupyter. Keep those packages out of host closures.

## Homepage CSS, Linkding, and sec devShell (2026-12-25)

Scope: sync Homepage `derezzedCss` with the brighter `derezzed.info`
landing page from #1335, add Linkding on `r730xd` behind Kanidm
forward auth, and add a flake `sec` devShell beside `math`. PeerTube,
Vaultwarden, Matrix, sops secret files, and security CI jobs stay
unchanged. Only `r730xd` host behaviour changes.

Findings before the patch:

- `hosts/r730xd/default.nix` does not exist. The host entry point is
  `hosts/r730xd/configuration.nix`. Paperless, Miniflux, and Uptime
  Kuma are imported and enabled there. Linkding should follow that
  placement.
- Homepage `derezzedCss` still uses the pre-#1335 sun and grid: the
  stripe `mask-image` sits on the same `body > .fixed::after` rule as
  the `box-shadow`, which clips the bloom, and the grid is 1px at
  `0.32`/`0.28` opacity. `derezzed.info` now paints an unmasked halo
  plus a stronger 1.5px cyan/magenta grid with a light drop-shadow.
  Homepage has no extra DOM node for a separate `.sun`, so the
  dashboard sun should keep one pseudo-element, drop the clipping
  mask, paint the retro bands as a repeating gradient, and copy the
  landing-page halo, horizon spill, and grid values. Keep the existing
  translucent panels so cards and text stay readable.
- Pinned nixpkgs is `39b5f66b5e5b20ccd09f8bb68dfb44126068fe94`.
  `services.linkding` exists there: `address` defaults to
  `127.0.0.1`, `port` defaults to `9090`, SQLite is the default
  database, and `environmentFile` plus `settings` cover `LD_*`
  options. Port `9090` is Prometheus on `r730xd`. Nearby ports
  `9093`, `9094`, `9095`, and `9096` are also taken. Use
  `127.0.0.1:9091`.
- Allocated `r730xd` ports already include 80, 3000, 3001, 5055,
  5432, 6379, 6767, 7474, 7878, 7880, 8000, 8008, 8080, 8081, 8082,
  8083, 8085, 8090, 8096, 8099, 8181, 8222, 8384, 8686, 8989, 9000,
  9090, 9093, 9095, 9096, 9100, 9115, 9696, 2283, and 28981.
- Linkding bootstrap runs `create_initial_superuser` only when
  `LD_SUPERUSER_NAME` is set. A sops `LD_SUPERUSER_PASSWORD` would
  follow Miniflux and fail activation until the key exists.
  `LD_ENABLE_AUTH_PROXY` needs no secret: nginx overwrites
  `Remote-User` from oauth2-proxy, Linkding reads
  `HTTP_REMOTE_USER`, and the first Kanidm visit creates the local
  user. That matches Paperless header handling and Uptime Kuma's
  no-secret activation. Do not add a Linkding sops key.
- Linkding `/api` is the bookmark REST API, not an *arr API-key
  path. `bookmarks` must join the Paperless/`miniflux`/`status`
  exclusion so `/api` stays behind Kanidm and still receives
  `Remote-User`.
- Public hostname: `bookmarks.derezzed.info`. HAProxy must send that
  name to `r730xd_sso` (`192.168.1.2:8090`), not to `9091`. Leave
  `docs/public-endpoints.json` unchanged until the HAProxy ACL
  exists. Add Linkding to Homepage `General`.
- `flake.nix` already exports `devShells.x86_64-linux.math`. Add
  `devShells.x86_64-linux.sec` next to it with `gdb`, `rizin`,
  `binutils`, and Python 3 with `pwntools` and `pycryptodome`. Those
  attributes exist in the pinned nixpkgs and are not marked broken.
  Keep the packages out of host closures.

## Miniflux Kanidm SSO (2026-12-25)

Scope: `modules/features/sso-forward-auth.nix` and
`modules/features/miniflux.nix` on `r730xd`. After Kanidm sign-in,
Miniflux still asks for a local username and password. PeerTube,
Vaultwarden, Matrix, sops secret files, and security CI jobs stay
unchanged. Only `r730xd` host behaviour changes.

Findings before the patch:

- `sso-forward-auth.nix` copies oauth2-proxy
  `X-Auth-Request-Preferred-Username` into `Remote-User` only when
  `name == "paperless" || name == "bookmarks"`. Miniflux is already
  in `upstreams` and excluded from the *arr `/api` bypass, but nginx
  never sets `Remote-User` for `miniflux`. A client-supplied copy of
  that header would currently pass through.
- `miniflux.nix` sets loopback listen, `BASE_URL`, and
  `TRUSTED_REVERSE_PROXY_NETWORKS = "127.0.0.1/32"`, and leaves
  Miniflux on local password auth. Without `AUTH_PROXY_HEADER`,
  Miniflux ignores any proxy username and shows the login form.
- Pinned nixpkgs is `39b5f66b5e5b20ccd09f8bb68dfb44126068fe94`.
  `pkgs.miniflux` is 2.3.6. That release supports `AUTH_PROXY_HEADER`,
  `AUTH_PROXY_USER_CREATION`, and `DISABLE_LOCAL_AUTH`. Auth-proxy
  login requires `TRUSTED_REVERSE_PROXY_NETWORKS`, which this module
  already sets. `GET /` runs the proxy middleware: a trusted
  `Remote-User` creates a session and skips the form.
- The Kanidm `oauth2_proxy` client does not set
  `preferShortUsername`, so `Remote-User` is the SPN
  (`aljam@auth.<domain>`), matching Paperless and Autobrr.
  `ADMIN_USERNAME` is still `aljam`. Miniflux looks up the header
  with `UserByUsername`. With `AUTH_PROXY_USER_CREATION`, a mismatch
  would create a regular SPN user beside the `aljam` admin. Set
  `ADMIN_USERNAME` to the same SPN so `CREATE_ADMIN` creates the
  account `Remote-User` names. Usernames may contain `@` and `.`.
  `CREATE_ADMIN` is idempotent per username: if the database already
  has `aljam`, the next start also creates the SPN admin.
- NixOS `services.miniflux.config.CREATE_ADMIN` defaults to `1`, and
  the module asserts `adminCredentialsFile` whenever that is set.
  Keep the existing sops template and `adminCredentialsFile`.
  `CREATE_ADMIN` still needs `ADMIN_PASSWORD` even when interactive
  login later uses the proxy header.
- `DISABLE_LOCAL_AUTH = "1"` is supported in 2.3.6. Validation only
  requires an alternative source such as `AUTH_PROXY_HEADER`. It
  works alongside `adminCredentialsFile`: `CREATE_ADMIN` still
  creates the admin, then password login and HTTP Basic API auth are
  rejected. Leave it unset. Auth-proxy already skips the form on
  `GET /`, and keeping local auth preserves loopback break-glass
  plus password API clients.

## Desktop qFlipper, LibreSprite, K3b, and hexedit (2026-12-25)

Scope: add approved desktop packages `qFlipper`, `libresprite`,
K3b, and `hexedit` on `navi` and `oryx`. Skip `guitarix`,
`easyeffects`, `localsend`, `whipper`, and `redumper`. PeerTube,
Vaultwarden, Matrix, sops secret files, and security CI jobs stay
unchanged. Both desktops import `modules/roles/desktop-node.nix`, so
shared feature modules reach both hosts.

Findings before the patch:

- Pinned nixpkgs is `39b5f66b5e5b20ccd09f8bb68dfb44126068fe94`.
  `pkgs.qFlipper` is 1.3.3. The lowercase `qflipper` attribute is a
  throwing alias (`'qflipper' has been renamed to/replaced by
  'qFlipper'`). Use `qFlipper`.
- The package copies upstream `installer-assets/udev/42-flipperzero.rules`
  into `$out/etc/udev/rules.d/`. Those rules grant `uaccess` on Flipper
  Zero serial (`0483:5740`), DFU (`0483:df11`), ESP32 BlackMagic, and
  mark Flipper U2F as a security token. NixOS
  `hardware.flipperzero.enable` installs `pkgs.qFlipper` and adds it to
  `services.udev.packages`. That matches the existing YubiKey and
  Dolphin udev pattern.
- `modules/features/peripherals.nix` is already enabled on both
  desktops and currently installs only `solaar`. Put Flipper support
  there rather than in Home Manager, because udev rules are a NixOS
  concern.
- `tiled` lives in `modules/features/emulation.nix`, which
  `desktop-node` imports unconditionally. `libresprite` 1.2 belongs
  next to `tiled`. `users/aljam/modules/desktop/apps.nix` is the wrong
  place: Tiled is already a system package in the emulation module.
- `imhex` 1.38.1 is already in `emulation.nix` with the other
  ROM-hacking tools. `pkgs.hexedit` is 1.6, GPL-2.0-or-later, and
  evaluates with no alias. Add the CLI editor next to `imhex` rather
  than in `developer-tools.nix`.
- Top-level `pkgs.k3b` is missing. The Qt 6 package is
  `pkgs.kdePackages.k3b` 26.12.0, matching `kdePackages.partitionmanager`
  already used on the desktops.
- `kdePackages.k3b` wraps `PATH` with `cdrdao`, `cdrtools`,
  `dvdplusrwtools`, `libburn`, and related helpers, and prefixes
  `/run/wrappers/bin`. Those CLI tools do not need a second install for
  K3b itself to find them. Burning still needs the NixOS
  `programs.k3b` module: it installs `kdePackages.k3b` plus
  `dvdplusrwtools`, `cdrdao`, and `cdrtools`, and adds setuid wrappers
  for `cdrdao` and `cdrecord` owned by `root:cdrom` with `g+x`.
- `aljam` is not in `cdrom`. The wrappers are executable only by root
  and the `cdrom` group, so desktop-node should add `cdrom` to
  `users.users.aljam.extraGroups`, matching the existing `vboxusers`
  addition in `virtualbox.nix`. Keep that group off servers by setting
  it in `desktop-node.nix`, not `users/aljam/nixos.nix`.
- Enable `programs.k3b` from `desktop-node.nix` so both desktops get
  the wrappers. Do not add a new feature module for one program flag.
- `oryx` USBGuard blocks devices plugged in after boot. A Flipper Zero
  or USB optical drive inserted later stays blocked until
  `usbguard allow-device`. udev rules do not bypass USBGuard. `navi`
  does not enable USBGuard.

No new firewall ports or secrets. The K3b setuid wrappers are the
upstream NixOS burning path and stay limited to the `cdrom` group.

## r730xd backup coverage for Miniflux, Uptime Kuma, and Linkding (2026-12-25)

Scope: audit Restic and PostgreSQL backup coverage on `r730xd` for
Miniflux, Uptime Kuma, and Linkding, and add any missing jobs.
PeerTube, Vaultwarden, Matrix, sops secret files, and security CI
jobs stay unchanged. Only `r730xd` host behaviour changes.

Findings before the patch:

- `hosts/r730xd/configuration.nix` already runs Restic jobs for
  PeerTube media, Matrix media, Vaultwarden, Minecraft, Immich,
  Paperless, and Syncthing. None of those jobs include Miniflux,
  Uptime Kuma, or Linkding paths. Sanoid snapshots `mediapool/root`
  (so `/var/lib` has local rollback), but snapshots are not a
  substitute for a Restic job.
- `r730xd` does not import `modules/features/postgres.nix` and does
  not set `services.postgresqlBackup`. Matrix and PeerTube dumps
  stay on `r820`. Immich starts the local PostgreSQL on `r730xd`.
  Miniflux `createDatabaseLocally = true` adds database `miniflux`
  on that same instance (`user=miniflux host=/run/postgresql
  dbname=miniflux`).
- Immich's built-in dump writes under `/mnt/media/immich/backups`,
  which the `immich` Restic job already includes. Current Immich
  dumps with `pg_dump` of the Immich database only, so the
  `miniflux` database is not in that tree. Paperless on this host
  is SQLite under `/mnt/media/paperless`, not PostgreSQL.
- The `r820` PostgreSQL pattern is a consistent custom-format
  `pg_dump` into `/var/lib/restic-backup/postgresql/<db>.dump`,
  then a Restic job of that directory. Enabling `postgres.nix` or
  `services.postgresqlBackup` with an empty database list would
  dump every local database, including Immich, and duplicate the
  Immich dumps. Dump only `miniflux`, using the same `pg_dump
  --format=custom` and temporary-file rename as `postgres.nix`.
- Paperless and Vaultwarden SQLite state is backed up by a Restic
  job of the live data directory. There is no `sqlite3 .backup`
  helper on `r730xd`. Match that convention for Linkding and
  Uptime Kuma.
- NixOS `services.linkding.dataDir` defaults to `/var/lib/linkding`.
  Linkding uses a static `linkding` user, so that path is the real
  directory.
- NixOS `services.uptime-kuma` sets `DATA_DIR` to
  `/var/lib/uptime-kuma/` and `DynamicUser = true` with
  `StateDirectory = "uptime-kuma"`. systemd stores DynamicUser
  state in `/var/lib/private/uptime-kuma` and leaves
  `/var/lib/uptime-kuma` as a symlink. Restic does not follow
  symlinks, so the job must name the real directory
  `/var/lib/private/uptime-kuma`.
- Prometheus `ResticBackupFailed` matches
  `restic-backup-.*`, and `ResticBackupStale` uses the per-job
  success metric, so new jobs are covered without rule edits.
  `restic-backup.nix` already creates verify and restore-test
  timers for every job. Update `docs/BACKUPS.md` and
  `docs/hosts/r730xd.md` so the job inventory stays accurate.

## Uptime Kuma Kanidm login and declarative monitors (2026-12-25)

Scope: `modules/features/uptime-kuma.nix` on `r730xd`. Make Kanidm
forward auth the only login for `status.<domain>` and seed monitors
for every Homepage service plus Kanidm and Homepage. PeerTube,
Vaultwarden, Matrix, sops secret files, and security CI jobs stay
unchanged. Only `r730xd` host behaviour changes.

Findings before the patch:

- Pinned nixpkgs is `39b5f66b5e5b20ccd09f8bb68dfb44126068fe94`.
  `uptime-kuma` there is **2.5.13**. The NixOS module writes
  `services.uptime-kuma.settings` into the unit environment and
  already defaults `HOST` to `127.0.0.1` and `PORT` to `3001`.
  There is no `DISABLE_AUTH` (or equivalent) environment variable
  in that package. Do not invent one.
- Uptime Kuma 2.5.13 stores `disableAuth` and `trustProxy` as JSON
  values in the SQLite `setting` table (`true` / `false`, type
  `general`). `disableAuth` is the documented way to turn off the
  local login so a reverse proxy can own authentication. Auto-login
  then does `R.findOne("user")`, so a user row must exist. A fresh
  database has no user and sets `needSetup`, which would still show
  the local setup wizard after Kanidm.
- `trustProxy` must be true because the process sits behind the
  Kanidm nginx on loopback and that nginx sends `X-Forwarded-*`.
- `status` is already in `sso-forward-auth.upstreams` (port 3001).
  Unauthenticated requests get `307` to
  `https://home.<domain>/oauth2/start?...`. Default Uptime Kuma
  `accepted_statuscodes` is `["200-299"]` with `maxredirects` 10, so
  those SSO probes would follow Kanidm or fail the 3xx. SSO monitors
  should use `maxredirects = 0` and `["200-399"]` so a healthy gate
  is UP and 502/503/timeout is DOWN. Public names can use
  `["200-399"]`; SearXNG may answer `429`, and radio may answer
  `302`.
- Homepage lists Derezzed, Urbit, Forgejo, SearXNG, Paperless,
  Miniflux, Linkding, Jellyfin, Seerr, PeerTube, Radio, Immich,
  Sonarr, Radarr, Prowlarr, Bazarr, Lidarr, Autobrr, qBittorrent,
  Vaultwarden, Matrix, Matrix RTC, Grafana, and Uptime Kuma.
  Kanidm (`auth.<domain>`) and Homepage (`home.<domain>`) are
  missing from that list and should be monitored too. Hostnames
  must come from `config.networking.myDomain`.
- `python3Packages.uptime-kuma-api` in this pin is **1.2.1**, which
  only supports Uptime Kuma 1.21.3–1.23.1. It is the wrong client
  for 2.5.13. `autokuma` **2.0.0** supports Kuma v2 and file-based
  monitors, but it still needs a running server, a user, and
  `disableAuth` (or stored credentials). First boot still needs a
  SQLite step, so AutoKuma would be a second moving part. `sqlite`
  is enough.
- NixOS `services.uptime-kuma` uses `DynamicUser = true` and
  `StateDirectory = "uptime-kuma"`. The real database is
  `/var/lib/private/uptime-kuma/kuma.db`; `/var/lib/uptime-kuma` is
  a symlink. SQLite uses WAL. Never write `kuma.db` while
  `uptime-kuma` is running. A oneshot can wait until the schema
  exists (HTTP on `127.0.0.1:3001` is enough), stop the unit, apply
  an idempotent reconcile as root, restore the DynamicUser
  ownership, and start the unit again. Skip the stop/start when the
  managed rows already match, so later boots do not bounce Kuma.
- Identify managed monitors by description `nixlab:<id>` (groups
  `nixlab:group:<name>`). Upsert those rows. Leave any monitor
  without that marker alone so UI-added checks survive a redeploy.
- Keep all of this in `uptime-kuma.nix` plus one provision script.
  Do not open ports, add secrets, or change PeerTube, Vaultwarden,
  or Matrix.

## Shared Obsidian vault on Syncthing (2026-12-25)

Scope: share an Obsidian notebook across `navi` and `oryx`, using the
Syncthing hub already on `r730xd` from merged
[#1317](https://github.com/aljam/nixlab/pull/1317). PeerTube, Vaultwarden,
Matrix, sops secret files, and security CI jobs stay unchanged.

Findings before the patch:

- Syncthing is already enabled. Desktops import `modules/features/syncthing.nix`
  from `desktop-node.nix` and run it as `aljam`:`users` with data in
  `/home/aljam` and config in `/home/aljam/.config/syncthing`. `r730xd`
  enables the same module with `dataDir = "/mnt/media/syncthing"`. `r730`
  and `r820` do not run Syncthing. Do not add a second Syncthing module.
- `pkgs.obsidian` is already in `users/aljam/modules/desktop/apps.nix`.
  `home-gui.nix` is imported only on the desktops through `hyprland.nix`.
  Obsidian is unfree; `nixpkgs.config.allowUnfree = true` is already set
  in `modules/roles/common.nix` and `flake.nix`. No new allowlist is needed.
- The GUI already binds `127.0.0.1:8384`. Port 8384 is in
  `networking.internalOnlyPorts` and the Syncthing module asserts it stays
  off `allowedTCPPorts`. `openDefaultPorts` is false. Sync `22000/tcp+udp`
  and discovery `21027/udp` are source-restricted to
  `networking.sshAllowedSources` (`192.168.1.0/24` and `100.64.0.0/10`).
  Desktops apply that with iptables `extraCommands`; `r730xd` uses nftables
  `extraInputRules`. `tests/nftables-input-rules.nix` fails a desktop that
  sets `extraInputRules`. Leave the firewall as it is.
- `overrideDevices` and `overrideFolders` already default to false, so GUI
  pairing survives a rebuild. Declaring `settings.folders` with an empty
  device list would rewrite folder membership on start. Keep folders in the
  GUI until device IDs are recorded.
- Global discovery, relays, and NAT-PMP are already off. Local discovery
  stays on. Desktop `lanIp` values sit on `192.168.2.0/24`, which is not in
  `sshAllowedSources`, so desktop-to-desktop and desktop-to-hub sync uses
  Tailscale addresses (`networking.fleet.<host>.ip`) and the hub LAN address
  (`networking.fleet.r730xd.ip`). `r730xd` has no Tailscale client; campus
  `oryx` reaches the hub through the pfSense Tailscale subnet router.
- Desktop Restic already backs up `/home`. The `r730xd` `syncthing` job
  already backs up `/mnt/media/syncthing`. Put the vault at
  `/home/aljam/Documents/Obsidian` on the desktops and
  `/mnt/media/syncthing/Obsidian` on the hub so both copies stay in those
  jobs.
- Create those directories with `systemd.tmpfiles` and install a `.stignore`
  that skips `.obsidian/workspace*.json` so open-tab state does not conflict.
  `.stignore` is not itself synced, so each host needs its own copy.
- `scripts/check-security-invariants.py` checks HAProxy exposure, SOPS
  owners, and the deploy wrapper. Keeping 8384 off `proxyBackendPorts` and
  leaving the existing Syncthing assertions in place is enough for that
  check.

## Waybar appearance and interactivity (2026-12-25)

Scope: `users/aljam/modules/desktop/hyprland.nix` and
`users/aljam/modules/desktop/hyprland-vdesk-bar.nix`. PeerTube, Vaultwarden,
Matrix, sops secret files, and security CI jobs stay unchanged. Both `navi`
and `oryx` import these Home Manager modules through `home-gui.nix`.

Findings before the patch:

- Hyprland on these hosts uses `configType = "lua"`. With a Lua config,
  `hyprctl dispatch` is a shorthand for `eval 'hl.dispatch(...)'` and expects
  a dispatcher object such as `hl.dsp.focus({ workspace = "3" })`. The old
  string form `hyprctl dispatch vdesk 3` does not work.
- The locked `hyprland-virtual-desktops` plugin (`89d7be61`) still registers
  the classic dispatchers `vdesk`, `nextdesk`, `prevdesk`, `cyclevdesks`, and
  `backcyclevdesks`. Under Lua it also exposes
  `hl.plugin.virtual_desktops.vdesk()`, `.nextdesk()`, and `.prevdesk()`.
  Those Lua functions run immediately and return a boolean, so they are not
  `hl.dsp` objects. The working click/scroll commands are
  `hyprctl eval 'hl.plugin.virtual_desktops.vdesk("N")'`,
  `hyprctl eval 'hl.plugin.virtual_desktops.nextdesk()'`, and
  `hyprctl eval 'hl.plugin.virtual_desktops.prevdesk()'`. Keybinds in
  `hyprland.nix` already call the same Lua functions.
- `nextdesk` creates a desk when the next one does not exist. The bar shows
  desks 1–9, so scroll cycling should wrap within 1–9 instead of creating
  desk 10.
- `hyprland-vdesk-bar.nix` forces `modules-left` to the nine desk modules
  plus `hyprland/window`. A launcher added only in `hyprland.nix` would be
  dropped. Empty inactive desks currently print nothing, so they cannot be
  clicked. The desk scripts poll every second and disable tooltips.
- Waybar CSS currently sets `font-family: "Inter"` only. Desktop hosts
  already install Inter through `rice-polish.nix` and Nerd Fonts through
  `modules/features/fonts.nix`. The fontconfig monospace default is
  `JetBrainsMono Nerd Font`, which is the family name Waybar should fall
  back to for the existing Nerd Font glyphs.
- `pavucontrol` is already in `users/aljam/modules/desktop/apps.nix`.
  `blueman`, `networkmanagerapplet`, `wlogout`, and `rofi` are already in
  `hyprland.nix`. `kitty` is enabled in `kitty.nix`. `htop` is in
  `modules/roles/common.nix`. `ncdu` is in `users/aljam/modules/core/shell.nix`.
  `playerctl` is in `desktop-node.nix`. PipeWire is enabled in `audio.nix`;
  `desktop-node.nix` notes that WirePlumber follows PipeWire by default, so
  `wpctl` is available without a second package.
- `networkmanagerapplet` provides `nm-connection-editor`. No new services,
  firewall ports, or secrets are required.

## Hide empty Waybar workspaces (2026-12-25)

Scope: `users/aljam/modules/desktop/hyprland.nix` and
`users/aljam/modules/desktop/hyprland-vdesk-bar.nix`. PeerTube, Vaultwarden,
Matrix, sops secret files, and security CI jobs stay unchanged. Both `navi`
and `oryx` import these Home Manager modules through `home-gui.nix`.

Findings before the patch:

- `home-gui.nix` imports `hyprland.nix` and then `hyprland-vdesk-bar.nix`.
  The vdesk module forces `modules-left` to the nine `custom/vdesk-N`
  widgets, so the live Hyprland bar does not show `hyprland/workspaces`.
  Both modules still need the empty-workspace change: the workspaces
  module remains the fallback in `hyprland.nix`, and the vdesk widgets
  are what the user actually sees.
- `"hyprland/workspaces"` currently sets `persistent-workspaces."*" = [1..9]`.
  Waybar 0.16.0 documents that persistent workspaces are listed even when
  they do not exist. Removing that block restores the default: only
  existing workspaces (active or populated) are shown. `#workspaces button`
  CSS has padding and margin, but unused buttons are not created, so that
  CSS does not leave empty slots.
- Each `waybar-vdesk` script always prints `{"text": "<desk>", ...}`,
  including for empty inactive desks with class `empty`. The comment in
  the module says this is so empty desks stay clickable. That is why
  desks 1–9 always occupy the bar.
- Locked nixpkgs pins Waybar 0.16.0. In `src/modules/custom.cpp`, a custom
  module hides its event box when exec stdout is empty or the exit code is
  non-zero. With `return-type = "json"` and the default `format = "{text}"`,
  it also hides when the formatted string is empty, which includes
  `{"text": ""}`. `hide-empty-text` is only required when `format` adds
  static content; these desk modules do not set `format`.
- CSS cannot replace that hide. The `#custom-vdesk-*` rules set
  `min-width: 28px`, `min-height: 28px`, `margin: 6px 2px`,
  `padding: 0 8px`, and a background. If a module stayed visible with
  empty text, those rules would still draw a ghost pill. Printing empty
  text (or empty stdout) is what actually removes the widget; GTK then
  drops it from the bar layout, including `spacing = 8`.
- Keep the active desk visible even when it has no windows, and keep any
  desk with at least one client visible, clickable, and styled. Empty
  inactive desks can still be reached with `SUPER+1..9` and bar scroll
  cycling. No new services, firewall ports, or secrets are required.

## Waybar Rofi launcher icon (2026-12-25)

Scope: `users/aljam/modules/desktop/hyprland.nix`. PeerTube, Vaultwarden,
Matrix, sops secret files, and security CI jobs stay unchanged. Both `navi`
and `oryx` import this Home Manager module through `home-gui.nix`.
`hyprland-vdesk-bar.nix` keeps `custom/launcher` first in `modules-left`
and does not restyle `#custom-launcher`.

Findings before the patch:

- `"custom/launcher"` already uses a single Nerd Font glyph `U+F313`
  (`nf-linux-nixos`, ``) with no surrounding spaces. Click still runs
  `rofi -show drun`, and the tooltip stays `Applications`. Leave those
  fields unchanged.
- Waybar CSS sets `font-family: "Inter", "JetBrainsMono Nerd Font", sans-serif`
  and `font-size: 14px`. Inter has no `U+F313`, so the launcher falls
  through to `JetBrainsMono Nerd Font`. Desktop hosts already install
  `nerd-fonts.jetbrains-mono`, which ships the NF, NFM, and NFP families.
- In the NF variant, `U+F313` has advance width 600 and ink from x=0 to
  x=1000. At 14px the layout cell is about 8.4px while the snowflake is
  14px wide, so the glyph overflows the pill to the right by about 2.8px
  and sits off-center. NFP uses advance 1000 for the same ink, so the
  glyph is horizontally centered. NFM is centered too, but the snowflake
  is scaled down into one cell and stays small.
- The shared pill rule gives `#custom-launcher` `padding: 0 10px` and
  `margin: 6px 2px` inside a 44px bar, so the pill is 32px tall. A 22px
  NFP snowflake is 22px wide and 20px tall, which is noticeably larger
  than the 14px bar text and still fits without clipping. Equal 10px
  horizontal padding stays optically balanced once the advance matches
  the ink. `min-width: 32px` and `min-height: 32px` keep the pill square
  enough for the larger icon.
- Keep the Catppuccin Mocha `#89b4fa` color and the existing
  `#custom-launcher:hover` background. No new services, firewall ports,
  or secrets are required.

## Desktop ffmpeg (2026-12-25)

Scope: install `ffmpeg` on the desktop hosts `navi` and `oryx`. PeerTube,
Vaultwarden, Matrix, sops secret files, and security CI jobs stay
unchanged. Both desktops import `modules/roles/desktop-node.nix` and
`users/aljam/home-gui.nix`.

Findings before the patch:

- `ffmpeg` and `ffmpeg-full` are not declared as desktop packages on
  `navi` or `oryx`. Host files, `desktop-node.nix`, `common.nix`,
  `developer-tools.nix`, and the Home Manager package lists do not
  install either attribute.
- `pkgs.ffmpeg` is used only as a build/runtime helper on servers:
  `modules/features/radio.nix` on `r730xd` calls the store path, and
  `modules/features/peertube.nix` puts `ffmpeg-full` on the PeerTube
  service `path` and `ffmpeg` in that host's `environment.systemPackages`.
  Those copies do not reach the desktops.
- `users/aljam/modules/desktop/apps.nix` already installs `mpv` and
  `yt-dlp`. `home-gui.nix` is imported only on the desktops through
  `hyprland.nix`. A previous review put `yt-dlp` next to `mpv` because
  it is a media tool rather than a developer or networking package.
  `ffmpeg` belongs in that same list so `yt-dlp` can find it on the
  user `PATH`.
- `modules/roles/desktop-node.nix` `environment.systemPackages` holds
  session CLI tools (`brightnessctl`, `playerctl`, `gparted`, `ntfs3g`).
  Adding `ffmpeg` there would also work, but it would split media CLIs
  across NixOS and Home Manager. Keep one copy in `apps.nix`.
- Prefer `ffmpeg` over `ffmpeg-full`. The default package is enough for
  desktop transcoding and `yt-dlp` merging. `ffmpeg-full` stays on
  PeerTube for NVENC. No new services, firewall ports, or secrets.

## Radio Beats resume after a one-minute pause (2026-12-25)

Scope: `modules/features/radio-visualizer.html` only. `radio.nix` and
`radio-visualizer.nix` stay unchanged. PeerTube, Vaultwarden, Matrix,
sops secrets, and security CI jobs stay unchanged. Only the radio page
served from `r730xd` changes.

The listener still cannot resume Derezzed Radio on Beats Studio after
pausing for about a minute on Android Vanadium. `#1312` made pause/stop
resume when already paused, muted the `<audio>` element during Android
soft-pause, and reported Media Session `playbackState` as `paused`.
Immediate resume can work; a pause of about a minute still fails.

Findings before the patch:

- nginx already sets `proxy_read_timeout` and `proxy_send_timeout` to
  `3600s` for Icecast mounts. Icecast `queue-size` is 8 MiB, about
  three minutes of 320 kbps audio. Neither default 60 s nginx timeout
  nor Icecast queue drain explains a one-minute pause while the client
  is still reading.
- `radio.derezzed.info` is Cloudflare-proxied. Cloudflare can close an
  idle proxied connection after about 100 s of no bytes. That matters
  only after the browser stops reading the live stream.
- Android soft-pause currently sets `audio.muted = true` and
  `gainNode.gain.value = 0`, leaves the element playing, and reports
  `playbackState = 'paused'`. Blink `HTMLMediaElement::EffectiveMediaVolume()`
  returns 0 when `muted()` is true. Chromium Android enables
  `kPauseMutedBackgroundAudio` by default: audio-only playback with
  player volume 0 is paused when the page is hidden. Locking the
  screen or switching apps therefore turns the keepalive into a real
  pause.
- The element `pause` handler then clears `softPaused`, unmutes, and
  leaves `wantPlaying` false. Chromium suspends a paused Media Session.
  After about a minute idle, Android drops that session, so later Beats
  `play`/`pause` commands never reach the page. That matches the
  reported one-minute failure.
- Reporting `playbackState = 'paused'` while the listener still needs
  headphone buttons is the same drop path `#1312` reintroduced. Before
  that change, Android kept `playbackState` at `playing` during
  soft-pause so the notification and session stayed alive. Gain-only
  silence left the element unmuted, so guessed playback state stayed
  playing and Beats sent `pause`. `#1312` already treats that second
  `pause` as resume, so muting the element is no longer required.
- Soft-pause resume currently unmutes when `lastProgressAt` is fresh.
  It does not treat a paused, ended, errored, stalled, `NETWORK_NO_SOURCE`,
  or low-`readyState` element as dead, and it does not reconnect a live
  stream whose `currentTime` froze while timers were throttled. A
  resume after Chromium paused muted background audio can therefore
  unmute a stale connection.
- `<audio>` is routed through `createMediaElementSource`. A suspended
  `AudioContext` makes `play()` succeed with silence. Resume already
  calls `audioCtx.resume()` and rebuilds a dead graph, but a long
  background pause must still recover a context that Android suspended
  after the keepalive player was paused.
- Desktop playback does not use Android soft-pause. The pause path
  there stays a real `audio.pause()`.

Fix: keep Android soft-pause as gain-only silence on an unmuted,
playing `<audio>` element; report Media Session `playing` while that
keepalive is alive; keep pause/stop as resume-when-not-audible; on
resume, reconnect with a cache-busted live URL when the element is
paused, ended, errored, stalled, or no longer advancing. Do not change
nginx, Icecast, Cloudflare, secrets, or other hosts.

## Radio lock-screen resume after `#1346` (2026-12-25)

Scope: `modules/features/radio-visualizer.html` only. `radio.nix` and
`radio-visualizer.nix` stay unchanged. PeerTube, Vaultwarden, Matrix,
sops secrets, and security CI jobs stay unchanged. Only the radio page
served from `r730xd` changes.

`#1346` kept the Vanadium media notification visible after a one-minute
locked-screen pause, but Beats Studio still cannot resume. The remaining
failures are in the page's Web Audio graph and resume watchdog.

Findings before the patch:

- `setupGraph()` already constructs `AudioContext` with
  `{ latencyHint: "playback" }`. Chromium Android bug 40779448 still
  needs that hint so the Web Audio thread is not shut down or silenced
  when the screen turns off on battery. Construction should fall back
  to `new AudioContext()` if the options form throws.
- Android soft-pause sets `gainNode.gain.value = 0`, which is digital
  silence (`-∞ dBFS`). Chromium `AudioStreamMonitor` /
  `AudibilityHelper` treats output below `-72.247 dBFS` as silent and
  drops the tab's audible state after about 2 s. A locked Vanadium tab
  that is no longer audible can then be throttled or frozen even while
  the media notification remains visible.
- `streamNeedsReconnect()` returns true when
  `performance.now() - lastProgressAt > STALL_MS` without first checking
  whether `audio.currentTime` advanced past `lastTime`. Hidden tabs
  throttle `timeupdate` and the 2 s `checkProgress` interval, so a
  healthy live element can look stalled after about a minute. Resume
  then calls `connect()` / `audio.src = ...` while the screen is locked,
  and Android can mute or reject that replacement `play()`.
- The same stall watchdog reconnects during Android soft-pause when
  `currentTime` has not been observed to move. While `document.hidden`
  that observation can be missing because timers were throttled, so the
  watchdog must not tear the stream down solely for that reason.
- `visibilitychange` only auto-resumes a paused `wantPlaying` element
  after the page becomes visible, and the `AudioContext` `statechange`
  handler only auto-resumes a paused `wantPlaying` element. Neither
  path should interrupt a locked Android soft-pause, but a healthy
  resume still has to restore gain from the live `currentTime` rather
  than from a stale progress timestamp.

Fix: keep `latencyHint: "playback"` with a constructor fallback; while
Android soft-pause is active, run a 20 Hz sine keepalive through a
dedicated gain of `0.0005` (about `-66 dBFS`) straight to
`audioContext.destination`, and stop it on resume, real pause, stop, or
the soft-pause timeout; treat `audio.currentTime > lastTime` as live
progress in `streamNeedsReconnect()` and skip hidden soft-pause stall
reconnects. A paused, ended, errored, or truly frozen stream still
reconnects on resume. Desktop pause/resume stays a real
`audio.pause()`. Do not change nginx, Icecast, Cloudflare, secrets, or
other hosts.

## Desktop TeX Live / LaTeX (2026-12-25)

Scope: install the complete TeX Live suite on the desktop hosts `navi`
and `oryx`. PeerTube, Vaultwarden, Matrix, sops secret files, and
security CI jobs stay unchanged. Both desktops import
`modules/roles/desktop-node.nix` and `users/aljam/home-gui.nix`.

Findings before the patch:

- No `texlive`, `texliveFull`, `texliveSmall`, `texliveMedium`,
  `texlive.combined.*`, `pdflatex`, `xelatex`, `lualatex`, `latexmk`,
  or `biber` package is declared anywhere in the flake. Host files,
  `desktop-node.nix`, `common.nix`, `developer-tools.nix`, the Home
  Manager package lists, and `flake.nix` `devShells` (`math`, `sec`)
  do not install a TeX distribution.
- `users/aljam/modules/desktop/apps.nix` already installs document
  tools (`libreoffice-qt`, `hunspell`, `xournalpp`, `obsidian`,
  `pdfcraft`). `home-gui.nix` is imported only on the desktops through
  `hyprland.nix`. A previous review put `ffmpeg` next to `mpv` in that
  list so both desktops receive one copy. TeX Live belongs in the same
  list: it is a user document toolchain, not a session CLI, developer
  tool, or server helper.
- `users/aljam/home.nix` is imported on every host, including `r730`,
  `r730xd`, and `r820`. Putting TeX Live in `packages.nix` or another
  core module would install it on the servers. Keep it in `apps.nix`.
- `modules/roles/desktop-node.nix` `environment.systemPackages` holds
  session CLI tools (`brightnessctl`, `playerctl`, `gparted`,
  `ntfs3g`). Adding TeX Live there would also work, but it would split
  document tools across NixOS and Home Manager. Keep one copy in
  `apps.nix`.
- `flake.nix` `devShells.math` and `devShells.sec` are course shells
  and must stay out of host closures. Do not add TeX Live there.
- Pinned nixpkgs is `39b5f66b5e5b20ccd09f8bb68dfb44126068fe94`.
  Top-level `texliveFull` is inherited from `texlive.schemes` and is
  the complete TeX Live scheme (`scheme-full`), including LaTeX,
  `pdflatex`, `xelatex`, `lualatex`, `latexmk`, and `biber`.
  `texlive.combined.scheme-full` is deprecated and marked for removal
  in Nixpkgs 27.05. Use `texliveFull`. Skip `texliveFullWithDocs`;
  the binaries and packages are enough for desktop use.
- `texliveFull` is a large closure. Adding the attribute does not
  require a new service, firewall port, or secret. `allowUnfree` is
  already set; the scheme licenses are free.

No new services, firewall ports, or secrets.

## NaitreHUD on desktop hosts (2026-12-25)

Scope: add `github:silrypboltec/NaitreHUD?ref=bleeding` to the flake and
install it on the desktop hosts `navi` and `oryx`. PeerTube, Vaultwarden,
Matrix, sops secret files, and security CI jobs stay unchanged. Both
desktops already share `desktopModules` in `flake.nix` and
`modules/roles/desktop-node.nix`.

Findings before the patch:

- NaitreHUD is not declared in `flake.nix`, `flake.lock`, host configs,
  `desktop-node.nix`, or the Home Manager package lists. The desktops
  currently run Hyprland plus Plasma 6 through SDDM
  (`modules/features/hyprland.nix`, `modules/features/graphics.nix`).
- The `bleeding` flake (`88051ec`) exposes `packages.{default,naitre}`
  (`naitre-nightly`), `nixosModules.naitre`, `hmModules.naitre`,
  `overlays.default`, `devShells.default`, and `formatter` (alejandra).
  There is no `homeManagerModules` output; the Home Manager module is
  `hmModules.naitre`.
- Upstream NixOS install is: flake input with `inputs.nixpkgs.follows`,
  import `nixosModules.naitre`, import `hmModules.naitre` as a Home
  Manager shared module, then `programs.naitre.enable = true`. The
  NixOS module installs the compositor, registers the `naitre` session,
  adds `wofi`, and sets naitre-specific portal config. The optional
  `services.displayManager.defaultSession = "naitre"` would replace the
  current Hyprland/Plasma default and is out of scope.
- `programs.naitre.enable` uses `lib.mkDefault` for portal, polkit,
  XWayland, and graphical-desktop settings, so it can sit beside the
  existing Hyprland and Plasma portal config. Session-specific
  `xdg.portal.config.naitre` does not override `hyprland` or `kde`.
- Enabling `wayland.windowManager.naitre` in Home Manager would write
  compositor config and helper scripts for a Naitre session. That is
  compositor configuration, not installation. Import the Home Manager
  module so the options exist, and leave the window manager disabled.
- Existing flake inputs from the same author (`jonabron`) follow
  `nixpkgs`. NaitreHUD's own `scenefx` input already follows its
  `nixpkgs`, so `inputs.nixpkgs.follows = "nixpkgs"` matches repo
  convention if evaluation against this flake's `nixos-unstable` pin
  succeeds.
- Wire the input through `desktopModules` in `flake.nix`. That list is
  already the shared extra-module set for `navi` and `oryx`, next to
  Plasma Manager, Flatpak, NUR, and the desktop overlays. Host files
  stay thin. Servers (`r820`, `r730`, `r730xd`) do not receive
  `desktopModules`.
- No new secrets, firewall ports, or default-session change. Keep
  Hyprland and Plasma as the current desktop sessions.

Fix: add the `naitre` flake input on `bleeding` with `nixpkgs.follows`,
lock only that input, import the NixOS and Home Manager modules from
`desktopModules`, and set `programs.naitre.enable = true`. Do not set
NaitreHUD as the default display-manager session.

## NaitreHUD session bootstrap (2026-12-25)

Scope: add the upstream `sessionVars` / `sessionBootstrap` block to the
shared desktop config for `navi` and `oryx`. Plasma stays the default
SDDM session. Hyprland stays enabled. PeerTube, Vaultwarden, Matrix,
sops secrets, and security CI jobs stay unchanged.

Findings before the patch:

- The `bleeding` README Home Manager example defines `sessionVars` and
  `sessionBootstrap`, then wires the script as
  `exec-once=${sessionBootstrap}` under
  `wayland.windowManager.naitre.modularize.additional`. It also sets
  `wayland.windowManager.naitre.enable = true` and
  `modularize.enable = true`.
- `hmModules.naitre` does not mention `sessionBootstrap`. Its
  `autostart_sh` helper can import a smaller systemd variable list and
  start `naitre-session.target`, but that file is written only when
  `autostart_sh` is non-empty, and the package default `config.conf`
  does not exec `~/.config/naitre/autostart.sh`. The README path is
  `exec-once` in the modularized config.
- `nixosModules.naitre` installs the compositor and session package. It
  does not create the bootstrap script or enable the Home Manager
  window manager.
- The current desktop wiring imports `hmModules.naitre` and leaves
  `wayland.windowManager.naitre.enable` false, so the bootstrap cannot
  run. Enabling the Home Manager module writes `~/.config/naitre/`
  files and a user `naitre-session.target`. Those files are unused in
  Hyprland and Plasma sessions. The target starts only when the
  bootstrap runs inside a Naitre session.
- Naitre reads `~/.config/naitre/config.conf` first, then
  `/etc/naitre/config.conf`. Enabling modularize writes the home
  config, so that file must keep a usable session. Source the packaged
  default config and append only the bootstrap `exec-once`. Do not copy
  the README's machine-specific autostart lines (`wlr-randr` for
  `eDP-1`, `nixmacs-wayland`, `island`, and the rest).
- Keep `naitre.hmModules.naitre` in `desktopModules` so
  `wayland.windowManager.naitre` options exist. Put the Home Manager
  configuration, including `sessionVars` / `sessionBootstrap`, in
  `users/aljam/modules/desktop/naitre.nix` next to `hyprland.nix`, and
  import that file from `users/aljam/home-gui.nix`. `home-gui.nix` is
  already imported only on the desktops. Do not change
  `services.displayManager.defaultSession`.

Fix: enable `wayland.windowManager.naitre` in
`users/aljam/modules/desktop/naitre.nix`, define the upstream
`sessionVars` / `sessionBootstrap` block there, and wire
`exec-once=${sessionBootstrap}` through `modularize.additional`.

## Dux Shell, Vicinae, and NaitreHUD main.conf (2026-12-25)

Scope: add Dux Shell (`dms`), the DMS plugin registry, Vicinae, and the
attached NaitreHUD `main.conf` on the desktop hosts `navi` and `oryx`,
using `github:silrypboltec/hailstorm-laptop` as the reference. Plasma
stays the default SDDM session. Hyprland stays enabled. Servers
(`r730`, `r730xd`, `r820`), PeerTube, Vaultwarden, Matrix, sops
secrets, and security CI jobs stay unchanged. Both desktops already
share `desktopModules` and `users/aljam/modules/desktop/naitre.nix`.

Findings before the patch:

- `dms`, `dms-plugin-registry`, and `vicinae` are not declared in
  `flake.nix`, `flake.lock`, host configs, or Home Manager modules.
  NaitreHUD is already installed; `naitre.nix` currently sources the
  packaged default config and starts `naitre-session.target`.
- `hailstorm-laptop` adds `dms` (`github:duxlabs-dev/dux-shell`) with
  no `nixpkgs.follows`, `dms-plugin-registry` with
  `inputs.nixpkgs.follows = "nixpkgs"`, and `vicinae`
  (`github:vicinaehq/vicinae`). NixOS imports
  `inputs.dms.nixosModules.dank-material-shell` and
  `inputs.dms-plugin-registry.nixosModules.default`. Home Manager
  shared modules import `inputs.dms.homeModules.dank-material-shell`
  and `inputs.vicinae.homeManagerModules.default`. Hailstorm also
  imports nixpkgs-unstable `programs/wayland/dux-shell.nix` because
  that host still pins `nixos-25.11`. This flake already pins
  `nixos-unstable`, so that extra import is unnecessary here.
- Current `dux-shell` flake outputs are
  `nixosModules.dank-material-shell` / `nixosModules.default`,
  `homeModules.dank-material-shell` / `homeModules.default`, and
  `packages.dms-shell` / `packages.default`. The Home Manager and
  NixOS option namespace is `programs.dank-material-shell`, not
  `programs.dux-shell`. `programs.dank-material-shell.quickshell.package`
  is a removed option: the Quickshell runtime is embedded as
  `dux-qt-runtime`. The default package is built from the flake, not
  `pkgs.dux-shell`. Hailstorm does not enable DMS in the current
  Home Manager config (it enables Noctalia instead); the requested
  enablement still belongs in `naitre.nix`.
- Pinned nixpkgs `23bf3288d87fd6d46b0f2ef6e7050b770839f5d6` has
  `pkgs.dux-shell`, `pkgs.quickshell`, and NixOS
  `programs.dux-shell` with `package` and `quickshell.package`.
  There is no `pkgs.unstable` overlay in this flake. The user's
  `programs.dux-shell` snippet matches that NixOS module, while the
  requested flake modules expose `programs.dank-material-shell`.
  Importing both and enabling both would start two `dms` units.
  Follow the flake modules, enable `programs.dank-material-shell` in
  Home Manager, and leave the nixpkgs NixOS module unused.
- `dms-plugin-registry` exposes `nixosModules.default` and
  `homeModules.default`. The module writes plugins onto
  `programs.dank-material-shell.plugins` when that option exists.
  Import the Home Manager module as well so plugin options resolve
  next to the Home Manager DMS enablement.
- Pinned nixpkgs has `pkgs.vicinae` 0.31.0. Neither that nixpkgs pin
  nor the locked Home Manager (`ed41c13`) ships a Vicinae module.
  Hailstorm configures `services.vicinae` with systemd enable,
  `autoStart`, and `USE_LAYER_SHELL=1`. Current Vicinae flake
  `homeManagerModules.default` uses `programs.vicinae` and renames
  the old `services.vicinae` options. Add the `vicinae` input, import
  the Home Manager module, set `package = pkgs.vicinae`, and keep
  Hailstorm's systemd defaults. Skip `vicinae-extensions`; that extra
  input is not required to run the launcher.
- DMS Home Manager `systemd.target` defaults to
  `config.wayland.systemd.target`. Vicinae `systemd.target` defaults
  to `graphical-session.target`. Binding either service to those
  targets would start the shell or launcher in Plasma and Hyprland.
  NaitreHUD already creates user `naitre-session.target`, and the
  existing bootstrap starts that target only inside a Naitre session.
  Set both systemd targets to `naitre-session.target`.
- `hmModules.naitre` writes `~/.config/naitre/main.conf` from
  `wayland.windowManager.naitre.settings` when modularize is enabled.
  Default `modularize.config` then sources that file. The current
  `naitre.nix` leaves `settings` empty and sources the packaged
  default from `modularize.additional`. Put the attached `main.conf`
  in `settings`, keep `exec-once=${sessionBootstrap}` in
  `modularize.additional`, and drop the packaged-default `source=`
  line so the user config is the session config.
- The attached `main.conf` matches Hailstorm
  `files/config/naitre/main.conf`. Keep the user's binds, including
  author-specific paths (`~/.scripts/dmenu.sh`, `nixmacs-wayland`,
  `~/Geex/files/scripts/waybar.sh`) and the laptop `eDP-1` monitor
  rule. Those commands fail only when invoked if the helper is
  missing. `programs.naitre` already installs `wofi`. Do not install
  every spawn target in this change.
- No new secrets or firewall ports. Do not set
  `services.displayManager.defaultSession`.

Fix: add the three flake inputs, lock only those inputs, import the
verified NixOS and Home Manager modules from `desktopModules`, enable
DMS and Vicinae in `naitre.nix` scoped to `naitre-session.target`,
and write the attached `main.conf` through
`wayland.windowManager.naitre.settings`.

## NaitreHUD faded screenshots (2026-12-28)

Scope: `users/aljam/modules/desktop/naitre-main.AKUTEN` on the desktop
hosts `navi` and `oryx`. Both hosts share that Home Manager config
through `users/aljam/modules/desktop/naitre.nix`. Hyprland and Plasma
screenshot binds stay unchanged. PeerTube, Vaultwarden, Matrix, sops
secrets, and security CI jobs stay unchanged.

Findings before the patch:

- Print runs `grim -g "$(slurp)"` and Shift+Print runs `grim`. `grim`
  and `slurp` are already on the desktop `PATH` through
  `modules/features/desktop-portals.nix`. DMS is enabled only for
  `naitre-session.target`. There is no `satty` or `hyprshot` bind.
- `animation.layer.enable` is on, with `animation.fade.out` and
  `animation.duration.close=250`. NaitreHUD `6e7054f` snapshots a
  closing layer in `unmaplayersurfacenotify` / `init_fadeout_layers`
  and fades that snapshot from `animation.fade.out.opacity=0.8` over
  250 ms. `grim` then captures the still-visible translucent overlay.
- slurp's layer namespace is `selection`. The current `layers` block
  only sets `rofi` zoom and `dynisland` blur. NaitreHUD AKUTEN layer
  rules support `animate` (`noanim`) and `blur` (`noblur`). The
  matching MangoWC rule is `noanim` plus `noblur` on `selection`.
- DMS `dms screenshot` uses namespace `dms:screenshot` and
  pre-captures outputs before mapping the overlay, so that path does
  not bake the selector into the image. The current Print binds do
  not call `dms screenshot`.
- `opacity.focused` and `opacity.unfocused` are both `1.0`, so
  unfocused-window dimming is not the cause.
- `#1382` set `system.hdr=on`. NaitreHUD README documents that
  screenshots of an HDR monitor can have wrong colors because most
  tools do not know about HDR. `naitre-hdr` switches capable outputs
  to BT.2020 PQ 10-bit and creates `wp_color_manager_v1`, but it uses
  the default wlroots screencopy managers and does not tonemap for
  color-unaware clients. `grim` writes those frames as sRGB, which
  looks dim and washed out. Hyprland already runs `navi` `DP-2` with
  `cm = "hdr"`. `oryx` `eDP-1` stays SDR unless the panel reports
  HDR support.
- DMS screenshot pre-captures, then writes 10-bit frames as 16-bit
  PNG with a cICP tag. It converts PQ to sRGB only on the annotate
  path. Default `dms screenshot` files can still look washed out in
  viewers that ignore cICP, and a wrong cICP tag on an 8-bit SDR
  buffer looks blown out. Switching Print to `dms screenshot` is
  not a reliable HDR fix.
- grim 1.4 can write 16-bit PNG from 10-bit screencopy buffers and
  still treats those pixels as SDR, so HDR shots look dim and
  washed out. ffmpeg is already installed on the desktops.

Fix: add layer rules that disable animation and blur on
`selection` and `dms:screenshot`; keep the grim/slurp Print binds
but run them through a small naitre-only helper that tonemaps a
16-bit or PQ-tagged capture to 8-bit sRGB. Leave `system.hdr=on`.
Do not change Hyprland binds, Plasma, secrets, or firewall ports.
## Desktop polish, hardening, and DMS plugins (2026-12-28)

Scope: declarative DMS plugins, NaitreHUD idle display power-off,
`oryx` power-manager cleanup, `oryx` Wi-Fi MAC randomization, and
NAS CIFS hardening. PeerTube, Vaultwarden, Matrix, Cloudflare
proxying, SSH source ranges, YubiKey `pam_u2f`, sops secrets, and
security CI jobs stay unchanged. `dankUpsMonitor` stays disabled.

Findings before the patch:

- Locked `dms-plugin-registry` (`d6d4217`) exposes plugin packages
  keyed by the registry `id`. The Home Manager module writes those
  packages to `programs.dank-material-shell.plugins.<id>` with
  `enable = mkDefault false`. Confirmed ids: `dankKDEConnect`,
  `nixMonitor`, `tailscaleDashboard`, `mangoWmLayoutManager`,
  `obsidianSearch`, `amdGpuMonitorRevive`, `dankUpsMonitor`.
  `nix eval` on `navi` currently reports
  `plugins.dankKDEConnect.enable = false`.
- Plugin runtime deps: `kdeconnect` and `tailscale` are enabled on
  both desktops; `obsidian` is in `aljam`'s Home Manager packages;
  `xdg-utils` (`xdg-open`) is already on the desktop system path;
  locked NaitreHUD (`6e7054f`) installs `hud-msg` and a `mmsg`
  symlink. `python3` is not in desktop `environment.systemPackages`
  or Home Manager packages, and `tailscaleDashboard` lists it as a
  dependency. `amdgpu_top` is absent on `navi`.
- PR [#1384](https://github.com/aljam/nixlab/pull/1384) is still
  open. `main` has `services.swayidle.enable = false` on `navi`.
  Hyprland already locks at 1800s and DPMS-offs at 2100s. The
  NaitreHUD idle path therefore needs the full `swayidle` block
  from that PR plus a 2100s `wlopm` timeout. Home Manager
  `swayidle` supports `timeouts[].resumeCommand`. The user unit
  sets `PATH` to bash only, so idle commands must use absolute
  store paths.
- `oryx` currently runs two power managers:
  `system76-laptop.nix` enables `hardware.system76.power-daemon`
  and sets `services.power-profiles-daemon.enable = false`, while
  `hosts/oryx/configuration.nix` forces PPD back on with
  `lib.mkForce true`. Desktop-node also enables
  `modules.features.power-profiles`. DMS NixOS
  `programs.dank-material-shell.enable` is false, so the DMS
  `mkDefault true` PPD assignment is inactive. `navi` has PPD on
  and no System76 power daemon. Gamemode on `oryx` currently calls
  `powerprofilesctl`.
- Locked nixpkgs NetworkManager options are
  `networking.networkmanager.wifi.scanRandMacAddress` (already
  default `true`) and `networking.networkmanager.wifi.macAddress`
  (currently `"preserve"` on `oryx`; `"random"` is a valid enum).
- `/mnt/share` is defined only in `modules/features/nas-mount.nix`
  and imported by `desktop-node`. Servers have no `/mnt/share`.
  Current options are credentials, `uid=1000`, `gid=1000`,
  `iocharset=utf8`, and `noperm`, with no SMB version pin.
  `aljam` is the desktop user (`group = users`, gid 100); the
  mount already presents files as `1000:1000`.

Fix: enable the listed DMS plugins in `naitre.nix` (AMD GPU
monitor and `amdgpu_top` on `navi` only; skip UPS monitor), add
`python3` for the Tailscale plugin, add the standalone NaitreHUD
`swayidle` lock plus `wlopm` display-off timeouts, keep System76
power on `oryx` with PPD forced off and gamemode pointed at
`system76-power` (gamemode overrides use `mkForce`), randomize
`oryx` Wi-Fi MACs, and pin the CIFS mount to `vers=3.1.1` with
explicit modes instead of `noperm`.
## NaitreHUD idle lock and polkit (2026-12-28)

Scope: add idle locking and GUI polkit prompts for NaitreHUD on the
desktop hosts `navi` and `oryx`. Plasma, Hyprland, servers, secrets,
YubiKey `pam_u2f`, and security CI jobs stay unchanged. Both desktops
already share `users/aljam/modules/desktop/naitre.nix`. The requested
`naitre-main.conf` is now `naitre-main.AKUTEN`.

Findings before the patch:

- `users/aljam/modules/desktop/hyprland.nix` enables `programs.hyprlock`
  and `services.hypridle`. Idle lock is 1800 seconds, DPMS is 2100
  seconds through `hyprctl`, and `before_sleep_cmd` is
  `loginctl lock-session`. Home Manager binds `hypridle.service` to
  `graphical-session.target`. `nix eval` on `navi` and `oryx` gives
  `services.hypridle.enable = true`, `systemdTarget =
  "graphical-session.target"`, and `services.swayidle.enable = false`.
- NaitreHUD `bleeding` (`6e7054f`) starts `naitre-session.target`, and
  that target `BindsTo` `graphical-session.target`. The same `hypridle`
  unit would therefore start in a NaitreHUD session. Its DPMS listener
  uses Hyprland-only `hyprctl`, and its lock command starts `hyprlock`.
  NaitreHUD implements `ext-idle-notify-v1`, idle inhibitors,
  `ext-session-lock-v1`, and `wlr-output-power-management-v1`, so a
  compositor-agnostic idle daemon can run there. `hyprlock` could also
  lock, but DMS is already the NaitreHUD shell and owns the session
  lock.
- DMS (`6380a08`) is enabled in `naitre.nix` and bound to
  `naitre-session.target`. Default idle lock timeouts are 0, and
  `lockBeforeSuspend` defaults to false, so DMS does not currently idle
  lock or lock before sleep. `loginctlLockIntegration` defaults to true.
  `dms ipc call lock lock` is a real IPC handler. Unlock falls back to
  `/etc/pam.d/login` when `/etc/pam.d/dankshell` is absent. `enableU2f`
  defaults to false. NaitreHUD sets `MANGO_INSTANCE_SIGNATURE`, so DMS
  detects the compositor as mango.
- `naitre-main.AKUTEN` already binds `Super + l` to
  `loginctl lock-session`. With DMS loginctl integration that reaches
  the DMS lock screen once DMS is running.
- Hyprland starts `polkit-kde-authentication-agent-1` from
  `hyprland-kde-services.nix`. Plasma starts its own agent. NaitreHUD
  starts neither. DMS `PolkitService` registers Quickshell's
  `PolkitAgent` unless `DMS_DISABLE_POLKIT=1`. The current `dms.service`
  does not set that variable. Starting the KDE agent as well would put
  two agents in the same NaitreHUD session.
- `security.polkit.enable` is already true on the desktops through
  `desktop-portals.nix` and the NaitreHUD NixOS module.

Fix: enable Home Manager `services.swayidle` in `naitre.nix`, bind it
to `naitre-session.target`, lock after 1800 seconds and before sleep
with `dms ipc call lock lock`, and skip `hypridle` only when
`XDG_CURRENT_DESKTOP` is `naitre`. Leave DMS as the polkit agent. Do
not add `pam_u2f`, a second locker, or Hyprland `hyprctl` commands.
## KISS/DRY and security pass (2026-12-28)

Scope: `flake.nix`, `hosts/`, `modules/`, and `users/aljam/`, including
NaitreHUD/DMS, desktop modules, r730xd services, nginx/SSO, firewall
rules, and systemd units. PeerTube, Vaultwarden, Matrix, the Matrix
sticker picker input, Cloudflare proxying, SSH source ranges, security
CI jobs, YubiKey PAM, and sops files stay unchanged.

### Findings to fix

1. **KDE Connect opens 1714-1764 to every source.** Locked nixpkgs
   `programs.kdeconnect.openFirewall` defaults to `enable`. Evaluation
   of `navi` and `oryx` shows `allowedTCPPortRanges` and
   `allowedUDPPortRanges` of 1714-1764. SSH, Syncthing, Sunshine, and
   Steam already source-restrict desktop ports. `oryx` is a campus
   laptop. Set `openFirewall = false` and accept those ports only from
   `networking.sshAllowedSources` plus the desktop/NAS LAN
   `192.168.2.0/24`, because `fleet.navi.lanIp` and `fleet.oryx.lanIp`
   sit on that subnet.

2. **Avahi opens UDP 5353 to every source.** `printing.nix` comments
   that the firewall stays closed, but nixpkgs
   `services.avahi.openFirewall` defaults to true. Evaluation of `navi`
   shows `5353` in `allowedUDPPorts`. Set `openFirewall = false` and
   accept 5353/udp from the same desktop sources as KDE Connect so
   driverless printer discovery still works on the home and desktop
   LANs.

3. **`aljam` is in `media` on every host, but only `r730xd` declares
   the group.** `users/aljam/nixos.nix` is imported by every host.
   Evaluation of `navi` has no `users.groups.media`. NixOS asserts the
   primary group, not extra groups, so evaluation succeeds and
   activation can fail when `usermod` adds a missing group. Declare
   `users.groups.media` next to the account.

4. **PipeWire is enabled twice on desktops.** `audio.nix` and
   `desktop-portals.nix` both set `services.pipewire`. Keep the audio
   module as the owner and drop the duplicate block.

### Left for the owner

- `maunium-stickerpicker-nix` is unused by Nix code and stays, per
  request.
- `restic-replication.nix` is imported by no host and stays as
  scaffolding.
- Loki remains plaintext and tenant-header-only on the LAN.
- LiveKit 7881/tcp and the RTC UDP range stay as Matrix requires.
- NAS CIFS still uses `noperm` and no explicit SMB version.
- NaitreHUD has no idle locker and does not start the KDE polkit
  agent; Hyprland does both.
- Seerr and Jellyfin still bind the fleet address because HAProxy
  reaches them directly.
- `oryx` still runs two power managers.
- nginx recommended headers remain owned by `static-site.nix` on
  `r730xd`.

## Navi Hyprland HDR washed-out blacks (2026-12-28)

Scope: `users/aljam/modules/desktop/hyprland.nix` on `navi` only.
Keep `cm = "hdr"` and `bitdepth = 10` on `DP-2`. `oryx`, NaitreHUD,
Plasma, PeerTube, Vaultwarden, Matrix, sops secrets, and security
CI/CD jobs stay unchanged.

Findings before the patch:

- `navi` `DP-2` already sets `bitdepth = 10`, `cm = "hdr"`,
  `sdrbrightness = 1.2`, and `sdrsaturation = 0.98`. HDMI-A-1 on
  `navi` and `oryx` `eDP-1` stay on Hyprland SDR defaults.
- Locked Hyprland `264cd9e` exposes Lua monitor fields
  `sdr_min_luminance` (float, default `0.2`) and
  `sdr_max_luminance` (integer, default `80`). Wiki monitorv2
  docs say to set `sdr_min_luminance` to `0.005` so SDR black
  matches HDR black, and that `80`–`400` is a reasonable
  `sdr_max_luminance` range with a likely value of `200`–`250`.
  The current defaults lift blacks and map SDR white to 80 nits,
  which reads as washed-out HDR.
- `sdrbrightness` / `sdrsaturation` default to `1.0`. The current
  `1.2` boost was compensating for the 80-nit SDR white level.
  With `sdr_max_luminance = 250`, that boost over-brightens SDR
  content. Reset both to `1.0`.
- Locked Hyprland registers `render:cm_sdr_eotf` as Lua key
  `render.cm_sdr_eotf`. Nested `hl.config({ render = { ... } })`
  is valid. The option is a string; Lua string parsing accepts
  numbers, and `NTransferFunction::fromString` maps `"2"` to
  `gamma22force` (treat unspecified and sRGB SDR apps as Gamma
  2.2). Wiki default is currently `"default"` / sRGB, which
  raises blacks on SDR apps. `hl.config` is shared by `navi` and
  `oryx`, so set the render option only when `host == "navi"`.
- Unknown Lua monitor or config keys become Hyprland config
  errors. The names above match `MONITOR_FIELDS` and
  `CONFIG_VALUES` on the locked revision.

Fix: keep HDR 10-bit on `navi` `DP-2`, add
`sdr_min_luminance = 0.005` and `sdr_max_luminance = 250`, set
`sdrbrightness` and `sdrsaturation` to `1.0`, and apply
`render.cm_sdr_eotf = 2` for `navi` only.

## Cleanuparr on r730xd (2026-12-28)

Scope: add Cleanuparr beside the existing `*arr` stack on `r730xd`.
PeerTube, Vaultwarden, Matrix, sops secret files, and security CI jobs
stay unchanged. Only `r730xd` host behaviour changes.

Findings before the patch:

- The flake root `nixpkgs` input already locks
  `08188e72276848880a783b2a36619fe3766f3173` (`nixos-unstable`,
  2026-12-26). `nix flake update nixpkgs` is a no-op. An unused
  `flake.lock` node named `nixpkgs` still records the older
  `3ec63636` revision; the live input is `nixpkgs_4`.
- That revision packages `pkgs.cleanuparr` 2.11.3 and does not
  declare `services.cleanuparr`. NixOS/nixpkgs#593588 landed on
  master on 2026-12-27 and is not on this `nixos-unstable` commit.
  Enabling a missing option would fail evaluation.
- `pkgs.cleanuparr` wraps `Cleanuparr` and `chdir`s into the
  read-only store path `$out/lib/cleanuparr`. Without
  `CLEANUPARR_CONFIG_PATH`, the process would try to write `config/`
  next to the binary. Cleanuparr 2.11.3 reads `PORT` (default
  `11011`), `BIND_ADDRESS` (default `0.0.0.0`),
  `CLEANUPARR_CONFIG_PATH`, and `CLEANUPARR_LOGS_PATH`. It does not
  use `ASPNETCORE_URLS` or `CONFIG_DIR`.
- Autobrr is the closest existing pattern: a feature module under
  `modules/features/`, enabled from `media-node.nix`, dedicated
  system user, loopback bind, port in `proxyBackendPorts`, and
  Kanidm forward auth. Paperless, Miniflux, and Linkding keep their
  app ports on `internalOnlyPorts` instead. Cleanuparr should follow
  Autobrr because it is part of the `*arr` download stack.
- Allocated `r730xd` proxy ports already include 80, 3000, 3001,
  5055, 6767, 7474, 7878, 7880, 8008, 8080, 8081, 8082, 8083, 8090,
  8096, 8181, 8222, 8686, 8989, 9000, and 9696. SSO-only loopback
  ports also include 8085, 9091, and 28981. Port `11011` is unused.
- Cleanuparr authenticates `/api` with `X-Api-Key` or `apikey`, the
  same pair `sso-forward-auth.nix` already lets through for the
  other `*arr` apps. Leave `cleanuparr` on that `/api` path.
- Homepage `Downloads` already lists Sonarr, Radarr, Prowlarr,
  Bazarr, Lidarr, Autobrr, and qBittorrent. Add Cleanuparr there
  with icon `cleanuparr.png`.
- Public hostname `cleanuparr.derezzed.info` needs a pfSense ACL to
  `r730xd_sso` (`192.168.1.2:8090`). Leave
  `docs/public-endpoints.json` unchanged until that ACL exists.
- No SOPS secret is required for activation. After deploy, the UI
  setup wizard creates the local account; download-client and `*arr`
  API keys are entered there.


## Security review at 81443e61 (2026-12-29)

Scope: the flake, host and service modules, and CI workflows, reviewed by
reading and by evaluating the server configurations. No host was contacted.
Each fix is its own PR and changes `r730xd` only.

Fixed:

1. High: a dummy API key bypassed Kanidm for Cleanuparr. The forward auth lets
   `/api` through when any non-empty `X-Api-Key` header is present, for every
   upstream not on an exclusion list. Cleanuparr was not on it. In Cleanuparr
   2.11.3 the `AuthController` (`/api/auth`) is anonymous, and `POST /api/auth/setup/account` creates the admin account until setup is
   completed. This replaces the earlier advice in "Cleanuparr on r730xd" to
   leave it on that path. Fix: list the five apps that need the bypass, so new
   upstreams default to Kanidm. Reachability from the internet depends on a
   pfSense ACL that is outside this repository.
2. Low: `livekit-jwt-env` named restart units that do not exist (KG-11), so
   rotating the secret left both containers on the old value. Fixed in the
   matrix-rtc PR.
3. Low: Loki's gRPC port 9096 had no listen address, so it bound every
   interface with only the firewall in front. Fixed in the Loki PR. The fix
   also sets `common.instance_addr`; without it, log queries hang.

Left for the owner:

- KG-26 is still open and now wider. On 2026-12-29 the `Protect main` ruleset
  is disabled and the repository setting Allow auto-merge is on
  (`docs/ARCHITECTURE.md` says off). Every host deploys `main` nightly.
- All hosts trust the `hyprland`, `nix-gaming` and `lantian` caches
  (`nix-cache.nix`), which look desktop-only. Scoping them to
  desktops changes three servers, so it needs one PR per host.
- oauth2-proxy sets no `cookie-refresh`, so removing someone from `arr_users`
  may not end an existing session. Not tested against Kanidm.
- The `$arg_apikey` checks in `sso-forward-auth.nix` never match: nginx does
  not pass the query string to an `auth_request` subrequest, so `?apikey=`
  still redirects to Kanidm. This fails closed, so it was left as is. Remove
  the checks unless a client needs the query form.

No DRY extraction is proposed: no new block is repeated on three or more hosts.

## r730xd NeoForge Minecraft switch (2026-12-29)

Scope: replace the unused Fabric Minecraft server on `r730xd` with a NeoForge
1.21.1 server. Findings were recorded before editing.

Current state:

- `hosts/r730xd/configuration.nix` imports `modules/features/minecraft-fabric.nix`
  and sets `enable = false`, `openFirewall = false`, `maximumMemory = "6144M"`.
- The Fabric module uses `nix-minecraft` (`services.minecraft-servers`), accepts
  the EULA declaratively, stores data in `/var/lib/minecraft/fabric`, and runs
  as user `minecraft`. The unit is `minecraft-server-fabric.service`. Port
  25565 stays closed unless `openFirewall` is set.
- The restic job for `/var/lib/minecraft` was removed because the Fabric
  server was disabled and never initialised. `upgrade-rollback` leaves
  `minecraft-server-fabric` out of `criticalUnits` for the same reason.
- The locked `nix-minecraft` revision packages NeoForge, including
  `neoforgeServers.neoforge-1_21_1`. A hand-rolled installer service is
  unnecessary.

Mod jar `schizophrenia-3.8_test-neoforge-1.21.1`:

- CurseForge project 1223158 (TNK_Mods) lists 59 public files. None is named
  `3.8_test`. Alpha/beta filters, the files API, cfwidget, Modrinth, GitHub
  code search, and guessed `mediafilez.forgecdn.net` URLs did not produce that
  jar.
- Newest public NeoForge 1.21.1 file is
  `schizophrenia-neoforge-1.21.1-2.6.jar` (file id 9324015, 25 Oct 2026).
  Version 2.8 exists for other game versions, not for 1.21.1.
- Do not substitute 2.6 or any other version. Leave a writable mods directory
  so the requested jar can be dropped in.
- Public 2.6 `neoforge.mods.toml` requires only `neoforge` and `minecraft`.
  CurseForge lists no extra dependency mods.

Plan:

- Replace the Fabric module with a NeoForge 1.21.1 module that keeps the same
  port, firewall default, user, EULA, and memory settings.
- Enable it on `r730xd` only. Keep the firewall closed.
- Create `/var/lib/minecraft/neoforge/mods` as a writable directory.
- Restore the restic job for `/var/lib/minecraft` now that the server is
  enabled. Leave the Minecraft unit out of `criticalUnits` until first start
  is confirmed.
- Do not change CI workflows, PeerTube, Vaultwarden, or Matrix.

## r730xd Minecraft firewall (2026-12-30)

Scope: open the NeoForge Minecraft port on `r730xd` after #1399.

- `hosts/r730xd/configuration.nix` currently sets
  `modules.features.minecraft-neoforge.openFirewall = false`.
- The feature module passes that flag to `services.minecraft-servers.openFirewall`.
- Locked `nix-minecraft` opens TCP `server-port` (25565) when that flag is
  true. It opens UDP 25565 only when `enable-query` is set. Query is off, so
  this change opens TCP 25565 only.
- `openFirewall = true` puts 25565 in `allowedTCPPorts`, which admits any
  source that can reach the host. That matches the user's request to open
  the firewall to the server. pfSense WAN forwarding is outside this repo.
- `tests/nftables-input-rules.nix` does not forbid extra LAN-wide ports
  besides the named backend, Loki, NUT, and node-exporter ports.

Plan: set `openFirewall = true` on `r730xd` only, and update the host and
Minecraft docs that currently say the port is closed. Do not change CI,
PeerTube, Vaultwarden, or Matrix.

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
- `restic-replication.nix` is imported by no host, but tests and docs still
  reference it. Removing it is a product decision, not a dead-code proof.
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
