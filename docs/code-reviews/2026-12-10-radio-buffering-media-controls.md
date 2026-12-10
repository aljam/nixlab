# Radio: buffering behavior and media-control handling

Date: 2026-12-10

## Scope and files inspected

- `modules/features/radio.nix` (387 lines)
- `modules/features/radio-visualizer.nix` (192 lines)
- `modules/features/radio-visualizer.html` (1087 lines)
- `hosts/r730xd/configuration.nix` (reference)
- Prior radio reviews: `2026-12-04-radio-playback-stops-when-hidden.md`, `2026-12-04-radio-metadata-utf8-and-players.md`, `2026-12-09-radio-{playback-resume-v2,call-interruption-fix,media-controls-v3,call-resume-media-controls,media-final,resume-fix-v4}.md`
- `docs/runbooks/service-recovery-matrix.md` (reference)

Review lens, in order: security, KISS, DRY.

## Current behavior (with line references)

### Icecast / Liquidsoap (`radio.nix`)

- `burstSize = 1048576` (1 MiB), `queueSize = 4194304` (4 MiB), defined once at lines 14-15 and consumed by every mount through `mkMount` (line 98) and the global `<limits>` block (line 316). Burst < queue, satisfying the Icecast 2.4 requirement documented in the 2026-12-04 review.
- All four mounts (`/stream` plus the configured stations) are generated from one `mkMount` function (lines 87-117): identical burst-size, charset, public flag, and sops password placeholder. No per-mount drift is possible. **No DRY violation.**
- The Liquidsoap `output.icecast(...)` calls (lines 47-59, 70-82) pass no timeout or reconnect parameters. Liquidsoap's icecast output reconnects internally and `mksafe` keeps the source alive, so no explicit source-timeout is required for this configuration.
- Icecast is bound to `127.0.0.1` (line 12) with an assertion enforcing it (lines 380-385). No listener limits, no exposed admin endpoint beyond the nginx-fronted stream paths.

### Browser player (`radio-visualizer.html`)

- Audio element: `<audio id="radio" crossorigin="anonymous" preload="metadata">` (line 442 in the working tree; was `preload="none"` at HEAD). The element is recreated by `rebuildGraph()` (lines 745-780) because an `HTMLMediaElement` can only bind to one `MediaElementSourceNode`.
- Events handled in `bindAudioEvents` (lines 972-1003): `playing`, `waiting` ("Buffering"), `pause` (treated as an interruption while `wantPlaying`), `ended`/`error` (schedule reconnect). **`stalled` is not handled directly**, but `checkProgress` (lines 643-653) polls `currentTime` every 2 s and reconnects after 10 s without progress, which covers a stalled fetch.
- `preload="metadata"` on a live stream: browsers treat this as a weak hint and may fetch nothing for an infinite stream. It is harmless but does not reliably prime a buffer. `preload="auto"` would be the honest choice if a primed start matters; the tradeoff is bandwidth on page load. Left as-is (already staged in the working tree) and documented below.
- Reconnect: `scheduleReconnect` uses a fixed 2 s delay (line 488) with `clearTimeout` before every set, so at most one retry is ever pending. `wantPlaying` is the stop condition. **It can hammer the server** only in the sense of one request per 2 s while the stream is down — acceptable for a single-user homelab, and bounded. No jitter is needed.
- `wantPlaying` survives phone calls (pause handler does not clear it, lines 988-994), tab visibility (only `visibilitychange` -> hidden->visible triggers `attemptResume`, lines 1010-1012), and headphone unplug (same path). Autoplay rejection is distinguished from focus loss via `hasPlayed` (lines 494-497, 611-629).
- iOS Safari `interrupted` AudioContext state: `attemptResume` (lines 660-689) and the `statechange` listener (lines 704-708) key off `state !== "running"` / `state === "running"`, which covers `interrupted` as well as `suspended`. Handled.
- Duplicate reconnect/play logic: `connect()` is the single place that opens a connection; `attemptResume` replays the paused element or falls back to `rebuildGraph()+connect()`. The play button, Media Session `play`, and `visibilitychange` all funnel through `start()`/`attemptResume()`. **No consolidation needed.**

### Media Session

- Registered: `play`, `pause`, `stop`, `nexttrack`, `previoustrack` (lines 1054-1070); `seekbackward`/`seekforward`/`seekto` registered as `null`, which disables them cleanly (live stream has no seek target). Nonstandard `next`/`previous` aliases are deliberately not registered (they destabilized the Android notification, per the v3/v4 reviews).
- `playbackState` is driven by `isActuallyPlaying()` (lines 586-597), i.e. real audio state, not intent. Correct.
- Metadata is updated via the 5 s poll and on station change, with a change-key guard (lines 558-562) so the OS notification is not refreshed spuriously. Artwork URL has the `?v=` cache-buster stripped (line 554).
- Double-triggering prevention: the `play` handler returns early if `isActuallyPlaying()` (line 1055); the `pause` handler only acts if playing (line 1066). Browser-initiated and page-initiated paths converge on the same state machine.

## Concrete problems, ordered by user impact

1. **`dbg` is undefined (radio-visualizer.html:1016).** The TEMPORARY keydown debug listener calls `dbg(...)`, which does not exist anywhere in the file. Every keypress — including hardware media keys and headset buttons that arrive as key events — throws a `ReferenceError` in the page. This is the highest-impact defect because it is on the media-key path the task targets.
2. **`preload="metadata"` does not reliably prime a live stream.** Already changed in the working tree from `none`. It is not wrong, but the comment overstates the effect; for an infinite stream browsers typically ignore it. Keeping it (minimal blast radius) and documenting the `auto` alternative.
3. **No server-side change is justified.** burst-size (1 MiB) < queue-size (4 MiB) is already correct; a larger burst would increase startup catch-up but also persistent live-edge lag for every new listener (Icecast does not accelerate to catch up), so 1 MiB (~26 s at 320 kbps) is a reasonable trade for this homelab. No listener-limit or timeout change is warranted without runtime evidence.

## Proposed changes

### PR 1 — docs: this review

Adds `docs/code-reviews/2026-12-10-radio-buffering-media-controls.md`. No code change to `radio.nix`: the buffering/timeout tuning is already correct and DRY (single `mkMount`, shared `burstSize`/`queueSize`), and no new secret or exposed header is needed.

### PR 2 — fix: remove broken debug keydown listener in the radio visualizer

`modules/features/radio-visualizer.html`: delete the TEMPORARY `dbg` listener (line 1016). This also carries the already-staged `preload="metadata"` working-tree change (lines 439-442, 761) so the branch is coherent.

### PR 3 — not proposed

Media Session correctness and hardware-control synchronization are already implemented correctly (see findings above). No change proposed; proposing one would violate KISS.

## Risks and rollback

- PR 2 removes a debug line that currently throws on every keypress. Rollback: revert the commit. No service restart required for the HTML (nginx serves it from the nix store; a rebuild + reload of the visualizer derivation is needed to deploy, but no Icecast/Liquidsoap restart).
- No change to firewall, TLS, authentication, mount paths, station names, or secrets.

## Manual validation matrix

| Environment | Check | Expected |
| --- | --- | --- |
| Desktop Chrome | Open page, press play | Status reaches "Playing"; no console errors on keypress |
| Desktop Chrome | DevTools Network, leave tab backgrounded 10 min, restore | Single stream request; no reconnect storm; status "Playing" or brief "Reconnecting" |
| Android Chrome / GrapheneOS | Headset play/pause | Matches in-page button state |
| Android Chrome / GrapheneOS | Receive and end a phone call mid-playback | Pauses during call; resumes on visibility/focus return or explicit play; never plays during the call |
| iOS Safari | Background tab 10 min, then foreground | `attemptResume` path recovers; AudioContext `interrupted` handled |
| Hardware media keys (any of the above) | Play/pause/next/previous from headset or keyboard | Next/previous cycles stations; play/pause toggles; no `ReferenceError` in console |
| Wi-Fi -> mobile data mid-playback | Toggle network | `checkProgress` detects stall within 10 s and reconnects |
| Server side | `systemctl status icecast liquidsoap-radio nginx`; `journalctl -u liquidsoap-radio -u icecast --since "10 minutes ago"` | Both services active, no "fallen too far behind" in error log |
| Public endpoint | `curl -I https://radio.<domain>/stream` and one station mount | 200 with `icy-name: Derezzed Radio - All Music` |

## Facts that could not be determined from the repository

- The exact Liquidsoap version's icecast-output timeout parameter surface (the flake pins a version, but the parameter names are not documented in-repo). Confirm with `nix run nixpkgs#liquidsoap -- -i` or the Liquidsoap docs for the pinned version if a source-timeout is ever wanted.
- Whether the pfSense HAProxy layer in front of port 8090 adds buffering or timeouts that interact with these settings (outside this repo).
- Real-device behavior of the `interrupted` AudioContext path on iOS Safari (no device test was run in this sandbox).

## Checks run

- `nix flake check --no-build` and `nix fmt`: see the PR descriptions / terminal output. Nothing was built or deployed for `r730xd` from this sandbox.
