# Code review: radio stream stops and will not restart after losing focus

## Scope

The radio page (`modules/features/radio-visualizer.html`, served by nginx on `r730xd` port 8090) stops playing after the window loses focus or is minimized for a while. Pressing play afterwards does not start it again. This review covers the browser player and the Icecast limits it connects to.

Review lens, in order: security, KISS, DRY.

## Problems

### 1. The player never reconnects once the browser has paused it (primary cause)

The reconnect logic in the page ended with an early return when the audio element was paused:

```js
function scheduleReconnect() {
  if (audio.paused) return; // PR #900
  ...
}
```

The HTML media element rules set `paused` to true and fire `pause` before `ended` when a stream reaches its end. A dropped live stream therefore always arrived at `scheduleReconnect()` with `audio.paused === true`, and the function returned without scheduling anything. The status text read "Stream ended; reconnecting", but nothing reconnected.

Why it takes a while to show up: when the connection drops, the browser keeps playing what it already buffered (about 26 s at 320 kbps) and only then fires `ended`. A background tab hides that moment, so the page looks like it stopped some time after focus was lost.

Related defects in the same file:

- The play button called `audio.play()` on the ended element. An ended live stream has to be loaded again to reach the live edge, so play did nothing ("won't start").
- Nothing noticed a silent stall (connection open, no data). The status stayed on "Buffering" forever.
- Nothing retried when the tab became visible or focused again.

### 2. Icecast `burst-size` is larger than `queue-size` (secondary, separate PR #948)

`modules/features/radio.nix` sets `<burst-size>1048576</burst-size>` on every mount (PR #900) but leaves `<queue-size>` at the Icecast default of 524288. The [Icecast documentation](https://icecast.org/docs/icecast-2.4.1/config-file.html) says the burst must be smaller than the queue, otherwise listener connections can be aborted, and that listeners falling further behind than the queue are removed.

Reproduced locally with Icecast 2.5.0 (the version pinned by this flake) using a 320 kbps MP3 source and a listener with a small receive buffer. For roughly 13 to 26 s after a source connects, every new listener is removed immediately with `fallen too far behind, removing` and receives 0 bytes; with a 4 MiB queue the same test accepted every listener. Once the queue has filled, the default configuration also behaves normally. The window is short and only follows a source (re)connect, for example a Liquidsoap restart, so this is a contributing risk and not the main cause of the reported symptom.

## Changes

### Player (this PR)

- One flag, `wantPlaying`, records what the user asked for. Every recovery path keys off it instead of `audio.paused`.
- `connect()` assigns a `?t=` URL, so a reconnect is never served from a cached response, and calls `play()`. Every connection is a fresh live-edge request. A blocked autoplay (`NotAllowedError`) stops retrying and shows "Click play to start".
- `pause`, `ended` and `error` all schedule a reconnect after 2 s while `wantPlaying` is set.
- A 2 s interval watches `currentTime`. No progress for 10 s means the connection is dead and triggers a reconnect.
- `visibilitychange` and `focus` run the same recovery check immediately and resume a suspended `AudioContext`.
- `stop()` clears `wantPlaying`, cancels the timer, pauses, removes `src` and calls `load()` so the connection is released while paused.
- The play button follows `wantPlaying`. Media Session `play` and `pause` handlers make OS media keys count as user intent, so they do not fight the reconnect logic.
- Station switching only changes the station and reconnects if playback is wanted. The `audio.src` assignment in the legacy no-stations branch is removed so `connect()` is the single place that opens a connection (DRY).

### Icecast limits (companion PR #948)

- `burstSize` and `queueSize` are defined once in `radio.nix` and used by both mount templates.
- `<limits><queue-size>4194304</queue-size></limits>` (4 MiB, about 105 s of 320 kbps audio) is added to the Icecast config.

## Security and operational review

- No new ports, services, listeners or firewall changes. Icecast stays bound to `127.0.0.1`.
- No secret handling changes. Source passwords still come from the sops template placeholders.
- The page makes the same same-origin requests as before, plus the `?t=` query on the existing stream paths. Icecast accepts and ignores it.
- Retries are bounded to one connection attempt at a time, every 2 s or 10 s, and stop as soon as the user presses pause. A user who leaves the tab in the background keeps one open listener connection, which is the requested behavior.
- Trade-off: any pause that is not the in-page pause button or a Media Session pause (for example the browser pausing for an unplugged headphone) is treated as a dead stream and playback resumes. This is deliberate for "always plays".
- Chrome applies [intensive timer throttling](https://developer.chrome.com/blog/timer-throttling-in-chrome-88) to chained timers on a page that has been hidden for more than 5 minutes and silent for at least 30 s. If a stream drops in that state, the retry can be delayed by up to a minute. While audio is playing normally the page is exempt.
- The queue increase costs at most 4 MiB of memory per mount (four mounts), which is negligible on `r730xd`.

## Validation

Headless Chromium 158 against Icecast 2.5.0, a 320 kbps MP3 source and a small proxy that could drop or freeze the stream on demand:

| Scenario | Before | After |
| --- | --- | --- |
| Connection dropped | Buffered audio plays out, then `ended`, status "Stream ended; reconnecting", play button idle, never reconnects | Reconnected about 2 to 3 s after `ended`, playback resumes |
| Silent stall (socket open, no data) | "Buffering" indefinitely | Reconnects after 10 s without progress, retries every 10 s, recovers about 5 s after the source returns |
| Page frozen, stream dropped, page resumed 40 s later | Dead | Recovered |
| User pauses | Not applicable | Connection released, no reconnect attempts, play opens a fresh connection |
| External `audio.pause()` | Dead | Reconnected in 2 to 3 s |
| Station switch while playing or paused | Not covered | Correct mount, correct play state |

Repository checks on both branches: `nix fmt` made no changes, `nix flake check --no-build` passed, and the `r730xd` toplevel derivation evaluates. The rendered Icecast config on the companion branch contains one `<limits>` block with `queue-size` 4194304 and `burst-size` 1048576 on all four mounts. The system was not built or deployed here.

Limits of this validation: it was not run in your browser or on `r730xd`, and the pfSense HAProxy layer is outside this repository.

After deploying (restarting Icecast briefly interrupts the stream):

```sh
sudo systemctl restart icecast.service liquidsoap-radio.service
grep "fallen too far behind" /var/log/icecast/error.log
```

Then open the page, press play, minimize it for several minutes, and restore it. The status line should read "Playing" or briefly "Reconnecting" and never stay on "Stream ended".
