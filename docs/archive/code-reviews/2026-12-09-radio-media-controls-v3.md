# Radio: reliable media play/pause on GrapheneOS Chrome

Scope: `modules/features/radio-visualizer.html` only. Builds on `radio-playback-resume-v2`.

## Problem

On GrapheneOS Chrome, next/previous station works from headphones, but play/pause is unreliable. The media-session `pause` handler destroyed the stream (`removeAttribute("src")` + `load()`), and the `play` handler always reconnected. Browser-initiated pause/play and the page's own handlers could race, leaving the OS media session and the audio element out of sync.

## Changes

- `stop()` now pauses the audio element and clears reconnect timers without destroying the stream. Resume always reconnects at the live edge, so a stale paused connection is harmless.
- Media Session `pause` only acts when audio is actually playing; Media Session `play` starts playback when stopped, or recovers/reconnects when the listener still wants playback but the stream is paused/interrupted.
- This removes the destroy/recreate race between the browser's default pause/play handling and the page handlers.

## Behavior

- Headphone/car pause: pauses immediately; stream is kept but will be reconnected on resume.
- Headphone/car play: resumes if paused, reconnects if the stream was interrupted, or starts if stopped.
- Phone-call interruption behavior is unchanged: no retry during the call; resume on focus/visibility return.

## Risk

Client-side only; revert by reverting this PR.
