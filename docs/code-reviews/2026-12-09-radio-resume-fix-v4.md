# Radio: resume after calls, media keys, stable artwork

Scope: `modules/features/radio-visualizer.html` only. `radio.nix` is unchanged. Supersedes #1113, #1120, #1122, #1123 and #1124.

## Problems

1. A phone call pauses the `<audio>` element. Retrying `play()` while the call held audio focus could succeed, so the radio played during the call; treating the refusal as missing autoplay permission instead stopped recovery permanently.
2. `start()` awaited `audioContext.resume()` before `connect()`. After a call on GrapheneOS Chrome that promise can stay unresolved, so media/notification play never reconnected.
3. Media Session `playbackState` followed intent rather than real audio state, and the `pause` handler destroyed the stream, racing the browser's own pause/play handling.
4. Next/previous track did nothing useful; nonstandard `next`/`previous` handlers destabilized the Android notification.
5. The artwork URL carried a changing `?v=` cache-buster.

## Changes

- After playback has started, an interruption keeps `wantPlaying` but does not retry while the call holds audio focus. Resume happens on `visibilitychange`, `focus`, `pageshow` or `online`, or when the listener presses play.
- `start()` calls `audioContext.resume()` without awaiting it, then `connect()` immediately.
- `isActuallyPlaying()` drives the play button and `navigator.mediaSession.playbackState`.
- `stop()` only pauses; resume always reconnects at the live edge.
- Media Session: `play` starts whenever audio is not actually playing; `pause` acts only when playing; `stop`; `nexttrack`/`previoustrack` cycle `all-music` plus configured stations (list refetched on demand); seek actions cleared. Only standard actions are registered.
- Artwork is kept, with the `?v=` query stripped so the notification sees one stable URL per cover.

## Behavior

- Call with the screen off: paused; resumes when the page regains focus/visibility, or on play.
- Call with the page focused throughout: stays paused afterwards; press play (page, notification or headphones). Browsers give no reliable call-ended signal.

## Risk

Client-side only; revert by reverting this PR. If the notification still crashes with artwork, serve a stable pre-generated cover URL from `radio.nix`.
