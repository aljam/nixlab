# Radio: resume after phone calls without playing during a call

Scope: `modules/features/radio-visualizer.html` only. `radio.nix` is unchanged.

## Problem

A phone call pauses the `<audio>` element. Retrying `play()` while the call still holds audio focus can succeed on some Android devices, causing the radio to resume during the call. Conversely, treating the resulting `NotAllowedError` as refused autoplay permanently stops recovery.

## Changes

- After playback has started, an interruption keeps `wantPlaying` but does not retry while the call holds audio focus.
- The player resumes when the page becomes visible, focused, shown again (`pageshow`), or the network returns.
- The AudioContext resumes from a non-running state, but does not immediately reconnect the stream, preventing playback from restarting during an active call.
- Media Session: `playbackState` kept in sync; `play`, `pause`, `stop` handlers; `previoustrack`/`nexttrack` cycle stations; seek actions cleared (live stream).

## Behavior

- Phone call with the screen off: playback pauses; resumes when the screen wakes and the page regains focus/visibility.
- Phone call with the screen on and page focused: playback stays paused after the call; press play or lock/unlock the screen to resume. There is no reliable browser signal that distinguishes call end from an ordinary pause while the page remains focused.

## Risk

Client-side only; revert by reverting this PR. Not device-tested: please check an Android Chrome call and an iOS Safari call after rebuild.
