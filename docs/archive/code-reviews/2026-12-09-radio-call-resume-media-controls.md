# Radio: resume after phone calls and full media controls

Scope: `modules/features/radio-visualizer.html` only. `radio.nix` is unchanged.

## Problem

A phone call pauses the `<audio>` element. The `pause` handler called `scheduleReconnect`, whose `play()` was rejected with `NotAllowedError` while the call held audio focus. `connect()` treated that as refused autoplay and cleared `wantPlaying`, so recovery stopped permanently. On iOS Safari the AudioContext also enters `interrupted`, which the old handler (`suspended` only) ignored.

## Changes

- `hasPlayed` flag: after a first successful play, a `NotAllowedError` keeps `wantPlaying` and retries every 5 s instead of giving up. A refusal before first play still asks for a click.
- AudioContext `statechange` resumes on any non-`running` state and reconnects once it is running again.
- `recoverIfDead` resumes a non-running context; also runs on `pageshow` and `online`.
- Media Session: `playbackState` kept in sync; `play`, `pause`, `stop` handlers; `previoustrack`/`nexttrack` cycle stations; seek actions cleared (live stream).

## Risk

Client-side only; revert by reverting this PR. Not device-tested: please check an Android Chrome call and an iOS Safari call after rebuild.
