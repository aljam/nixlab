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

## Approved security hardening (2026-12-23)

Scope: current `main` at `d507721e`. Findings below were recorded before any
implementation edits. PeerTube, Vaultwarden, Matrix, the Matrix sticker picker,
encrypted SOPS files, HAProxy backend ports, and security CI jobs are out of
scope.

### Verified findings and intended changes

1. `modules/features/immich.nix` still sets `settings.passwordLogin.enabled = true`
   beside Kanidm OIDC on public `photos.*`. Disable local password login. Confirm
   Immich mobile OIDC before merge; the first admin is already bootstrapped.

2. `modules/features/sso-forward-auth.nix` sets `cookie.domain = ".${myDomain}"`.
   Live `Set-Cookie` for `_oauth2_proxy_csrf` is `Domain=derezzed.info; HttpOnly;
   Secure`. Narrowing that domain to host-only cookies would break SSO across
   `home.*`, `*arr`, Autobrr, and qBittorrent, because the Kanidm callback lives
   only on the portal hostname. Keep the shared cookie domain. Radio does not use
   cookies and already clears `Cookie` toward Icecast; drop cookies on the radio
   vhost as well. Do not strip cookies on `search.*`: SearXNG stores preferences
   in cookies.

3. The `*arr` `/api` location currently turns `auth_request` off. Live
   `https://sonarr.derezzed.info/api` returns 401 without Kanidm. Homepage in
   this repository only links to the apps; it has no *arr widgets. Phone apps
   still call the public `/api` with an API key. Keep that documented exception,
   and tighten it so a request without `X-Api-Key` or `apikey` must pass Kanidm.
   Browser UI calls keep working because the SSO cookie is present after login.

4. `modules/features/radio-visualizer.html` loads Butterchurn 2.6.7 and
   butterchurn-presets 2.4.7 from jsDelivr with no SRI. Vendor the pinned files
   into the Nix store with `fetchurl` hashes and serve them from the radio
   origin.

5. `docs/public-endpoints.json` omits public `photos.*`, `search.*`, `auth.*`,
   and `git.*`. Live probes:
   - `photos.derezzed.info` → 200
   - `auth.derezzed.info` → 303 then 200 after the edge check follows redirects
   - `git.derezzed.info` → 200
   - `search.derezzed.info` → 200 for a browser or Blackbox User-Agent, 429 for
     the default `curl` User-Agent used by `scripts/check-public-endpoints.sh`
     because SearXNG limiter/botdetection is on. Inventory `search` as
     `[200, 429]` so the edge check matches current behaviour. Do not change
     the CI script.

6. `modules/features/llama-inference.nix` declares `llama_api_key` without
   `mkSecret`. Switch it to `mkSecret`. Do not add a single
   `sopsExpectedOwners.llama_api_key` entry: r730 owns the secret as the
   inference user, while desktops own it as `aljam` through
   `opencode-secret.nix`.

7. `icecast_source_password` itself is already `mkSecret` mode `0400` owned by
   `icecast`. The Liquidsoap template is `0440` `icecast:radio` because
   Liquidsoap runs as a DynamicUser in group `radio` and authenticates to
   Icecast as the source. Isolating that template to Icecast only would stop
   streaming. Document that; do not change the mode.

8. Immich, SearXNG, and nginx are not on `systemdHardenedServices`. nginx on
   r730xd already has a conservative sandbox in `static-site.nix` that omits
   `ProtectSystem`, `ProtectProc`, and `ProcSubset`. Immich needs
   `/mnt/media/immich`, Unix sockets, and large uploads. SearXNG uses uWSGI and
   a local Redis Unix socket. Do not add these units to the shared baseline
   without a host test of one service at a time.
