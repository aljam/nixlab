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

## Fleet simplification, KISS, DRY, and security audit (2026-12-23)

Scope: current `main` at `d507721e`, with extra attention to Immich, SearXNG,
Waybar, Hyprland, radio, restic backups, nginx/SSO, and shared helpers. Secrets,
`.sops.yaml`, PeerTube, Vaultwarden, Matrix, and the Matrix sticker picker were
left unread or unchanged. SMART monitoring and offsite backups were out of
scope. Findings below were recorded before any implementation edits.

### Strengths

- SOPS secrets go through `mkSecret` / `mkSecrets`, which force owner-only mode
  `0400`. Radio, Grafana, Forgejo, and SearXNG keep secret values out of argv.
- HAProxy (`192.168.1.1`) remains the only LAN source allowed to reach backend
  ports. `ssoProtectedPorts` keeps the *arr / Homepage / Autobrr / qBittorrent
  ports off that allowlist so traffic has to pass nginx on `8090`.
- Immich and SearXNG bind to loopback and reuse the existing nginx `:80`
  backend. Icecast stays on `127.0.0.1:8000`. oauth2-proxy trusts only
  `127.0.0.1`.
- Loki's firewall now allows fleet addresses rather than the whole LAN `/24`.
- Shared helpers (`mkSecret`, `media-storage.nix`, `llama-inference.nix`,
  `reverse-proxy-backends.nix`, systemd hardening) already cover the common
  cases. Immich and SearXNG nginx vhosts live on one host, so a new shared
  nginx abstraction is not justified.

### Safe cleanup selected for this change

These items do not change host behaviour, HAProxy reachability, secrets, or
security CI:

- `flake.nix` imported `modules/features/hyprland.nix` while
  `modules/roles/desktop-node.nix` already imports the same module.
- `modules/roles/media-node.nix` declared `users.groups.media` even though
  `media-storage.nix` (imported by Servarr and radio) already does.
- Unused module arguments and a dead `system` binding in recently touched
  Hyprland / media / Grafana helper files.
- Grafana repeated `mode = "0400"` even though `mkSecret` already forces it.
- `aljam_password` was declared without `mkSecret`.
- Root-secret allowlist entries for Icecast passwords that are either unused
  (`icecast_relay_password`) or owned by `icecast`, not root.
- `sopsExpectedOwners` omitted several in-scope secrets whose owners are
  already correct (Immich, SearXNG, Icecast, restic, Prometheus pfSense CA,
  `aljam_password`).

### Remaining security findings (need approval)

| Severity | Location | Risk | Recommended fix |
|---|---|---|---|
| Medium | `modules/features/sso-forward-auth.nix` `/api` with `auth_request off` | Stolen *arr API keys work without Kanidm | Keep as documented widget/mobile exception, or put `/api` behind SSO and give clients another path |
| Medium | `modules/features/immich.nix` `passwordLogin.enabled = true` | Public `photos.*` still accepts local passwords beside Kanidm OIDC | After bootstrap, disable password login if mobile OIDC is confirmed |
| Medium | `modules/features/sso-forward-auth.nix` `cookie.domain = ".${myDomain}"` | SSO cookies are sent to public siblings such as `radio.*` and `search.*` | Narrow the cookie domain or strip cookies on public static vhosts |
| Medium | `modules/features/radio-visualizer.html` jsDelivr scripts without SRI | CDN compromise runs in the radio origin | Vendor Butterchurn into the Nix store, or pin with SRI and CSP |
| Medium | `docs/public-endpoints.json` | `photos.*`, `search.*`, `auth.*`, and `git.*` are public but not in the edge inventory | Add them with the correct expected status codes |
| Low | Immich / SearXNG / nginx units | Not on `systemdHardenedServices` | Add one service at a time after a host test |
| Low | `modules/features/llama-inference.nix` `llama_api_key` | Secret declared without `mkSecret` | Switch the declaration to `mkSecret` |
| Low | `modules/features/radio.nix` liquidsoap template `0440` | Liquidsoap can read the Icecast source password | Accept, or isolate the source password to Icecast only |

### Remaining KISS / DRY proposals (need approval)

| Location | Impact | Proposal |
|---|---|---|
| `modules/features/recyclarr.nix`, `media-node.nix`, Homepage Recyclarr tile | Dead import, incomplete module, Homepage link to a service that is not running | Finish Recyclarr or remove the import, policy entries, and Homepage tile |
| `modules/features/restic-replication.nix` | Orphan module; offsite replication is deferred | Leave in place until an offsite target exists |
| `sso-forward-auth.nix` port `8090` allowlist owned by radio-visualizer | Disabling the visualizer would fail the SSO assertion | Let SSO own `networking.proxyBackendPorts = [ 8090 ]` after confirming HAProxy still reaches `be_sso` |
| Identical `disk-health` blocks on `r820`, `r730`, `r730xd` | Three-host repetition | Enable disk-health from `server-core` only if every future server should get it |
| `node-exporter.nix` and `disk-health.nix` both enable smartd | Duplicate SMART enablement | Keep smartd in disk-health; confirm desktops still get the coverage they need |
| `prometheus-server.postgresCaFile` never set | `pfsense-root-ca-prometheus` is decrypted but unused | Wire the CA and `tls_postgres` probe, or stop declaring the unused secret |
| Duplicate `programs.kdeconnect` / `brightnessctl` on desktops | Harmless overlap between `hyprland.nix` and `desktop-node.nix` | Keep one owner if a later desktop-only cleanup is approved |
| `features.streamdeck.enable` | Option namespace differs from `modules.features.*` | Rename with an alias if a desktop cleanup is approved |
