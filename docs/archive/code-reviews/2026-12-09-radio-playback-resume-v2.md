# Radio: phone-call resume and headphone media controls

Scope: `modules/features/radio-visualizer.html` only. `radio.nix` is unchanged.

## Problems

1. A phone call pauses the `<audio>` element. Retrying `play()` while the call still held audio focus could succeed on some devices, so the radio played during the call. Treating the refused `play()` as missing autoplay permission instead stopped recovery permanently.
2. Media Session `playbackState` followed the listener's intent (`wantPlaying`) rather than the real audio state, so after an interruption the OS saw "playing" while audio was paused and headphone play/pause did not work.

## Changes

- After playback has started, an interruption keeps `wantPlaying` but does not retry while the call holds audio focus. The player resumes when the page becomes visible, focused, shown again (`pageshow`), or the network returns.
- The AudioContext is resumed from any non-running state but does not trigger a reconnect, so audio cannot restart during a call.
- `isActuallyPlaying()` (`wantPlaying` and the audio element not paused/ended/errored) drives both the play button and `navigator.mediaSession.playbackState`; `playing` and `pause` events refresh it.
- Media Session handlers: `play`, `pause`, `stop`; `previoustrack`/`nexttrack` cycle stations; seek actions cleared (live stream).

## Behavior

- Call with the screen off: playback pauses; resumes when the page regains focus/visibility.
- Call with the page focused throughout: stays paused afterwards; press play (on page or headphones) to resume. Browsers give no reliable call-ended signal.

## Risk

Client-side only; revert by reverting this PR. Supersedes #1113 and #1120.
