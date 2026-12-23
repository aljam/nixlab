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

## Recyclarr enablement review (2026-12-23)

Scope: `modules/features/recyclarr.nix`, `modules/roles/media-node.nix`,
`hosts/r730xd/configuration.nix`, `modules/features/homepage.nix`,
`modules/features/security-policy.nix`, and the Sonarr/Radarr loopback bind in
`modules/features/sso-forward-auth.nix`. Only `r730xd` imports `media-node`.

Findings:

- `recyclarr.nix` is imported by `media-node` and never enabled. The module
  declares `radarr_api_key` and a hardening entry, and defines no service,
  timer, or TRaSH Guides configuration ([KG-16](KNOWN-GAPS.md#kg-16-recyclarr-is-disabled-and-incomplete)).
- Enabling the current stub would fail the `systemdHardenedServices` assertion,
  because no `recyclarr.service` exists.
- Historical revisions already used the nixpkgs `services.recyclarr` module,
  loopback URLs, and SOPS API keys for both Radarr and Sonarr. Later cleanups
  dropped the service body.
- Sonarr and Radarr listen on `127.0.0.1:8989` and `127.0.0.1:7878` behind
  Kanidm forward auth. Recyclarr should talk to those loopback URLs.
- API keys must stay out of the Nix store: declare them with `mkSecret` from
  `secrets/media.yaml`, owned by `recyclarr`, with `restartUnits` for
  `recyclarr.service`. `security-policy.nix` already maps `radarr_api_key` to
  `recyclarr`; `sonarr_api_key` needs the same mapping.
- Recyclarr is a scheduled CLI job with no web UI. The Homepage tile currently
  links to `https://recyclarr.<domain>`, which is not an SSO upstream and has
  no listener.
- The nixpkgs unit restricts address families to IPv4/IPv6. `r730xd` enables
  systemd-resolved, so the unit also needs `AF_UNIX` for local DNS.
- Recyclarr needs outbound HTTPS to fetch TRaSH Guides. It should start after
  Sonarr, Radarr, and the network.

Recommended change: finish the module with `services.recyclarr`, TRaSH
guide-backed quality profiles, both API-key secrets, enable it on `media-node`,
and remove the dead Homepage link. Do not add encrypted SOPS material in this
change. Activation needs `radarr_api_key` and `sonarr_api_key` in
`secrets/media.yaml`.
