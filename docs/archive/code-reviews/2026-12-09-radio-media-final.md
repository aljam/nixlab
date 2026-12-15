# Radio: phone-call resume and media controls

Scope: `modules/features/radio-visualizer.html` only. `radio.nix` is unchanged. Supersedes #1113, #1120, #1122 and #1123.

## Problems

1. A phone call pauses the `<audio>` element. Retrying `play()` while the call held audio focus could succeed, so the radio played during the call; treating the refusal as missing autoplay permission instead stopped recovery permanently.
2. Media Session `playbackState` followed intent (`wantPlaying`) rather than real audio state, so headphone play/pause desynced after interruptions.
3. The media-session `pause` handler destroyed the stream (`removeAttribute("src")` + `load()`), racing the browser's own pause/play handling on GrapheneOS Chrome.
4. Next/previous track did nothing useful.

## Changes

- After playback has started, an interruption keeps `wantPlaying` but does not retry while the call holds audio focus. Resume happens on `visibilitychange`, `focus`, `pageshow` or `online`, or when the listener presses play.
- AudioContext is resumed from any non-running state without triggering a reconnect.
- `isActuallyPlaying()` (`wantPlaying` and not paused/ended/errored) drives the play button and `navigator.mediaSession.playbackState`.
- `stop()` only pauses; resume always reconnects at the live edge.
- Media Session: `play` starts whenever audio is not actually playing; `pause` acts only when playing; `stop`; `nexttrack`/`previoustrack` cycle `all-music` plus configured stations (list refetched on demand if not loaded); seek actions cleared. Nonstandard `next`/`previous` aliases are not registered because they destabilized the Android notification.
- Notification artwork is kept (cover JPEG produced by `radio.nix`).

## Behavior

- Call with the screen off: paused; resumes when the page regains focus/visibility, or on play.
- Call with the page focused throughout: stays paused afterwards; press play (page, notification or headphones). Browsers give no reliable call-ended signal.

## Risk

Client-side only; revert by reverting this PR. If the notification crashes with artwork enabled, serve a stable pre-generated cover URL instead of the `?v=` cache-busted one.
