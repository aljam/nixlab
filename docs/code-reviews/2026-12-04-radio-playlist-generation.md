# Code review: radio playlist generation and Liquidsoap compatibility

## Scope

Fixes `liquidsoap-radio.service` startup failures caused by playlist generation and Liquidsoap 2.4.6 API compatibility.

## Problems

1. The original all-music playlist pipeline used:

```sh
find ... | grep -E '\\.(mp3|wav|flac|ogg|m4a)$' | sort > /run/radio/all-music.m3u
```

With `set -euo pipefail`, GNU `grep` exits `1` when no files match. That fails `ExecStartPre`, causing repeated service restarts and `start-limit-hit`.

2. Liquidsoap 2.4.6 requires the `synchronous` argument for `on_metadata`. The generated script called `on_metadata` without it, producing:

```text
Error 15: Missing arguments in function application: synchronous : bool.
```

## Changes

- Filter supported audio extensions directly with `find` rather than relying on `grep`.
- Keep the generated playlist at `/run/radio/all-music.m3u`.
- Fail with an explicit diagnostic when no supported audio files are found.
- Pass `synchronous = false` to both `on_metadata` callbacks so now-playing metadata handling does not block stream evaluation.
- Keep `process.run` unchanged; it does not accept `synchronous` in this Liquidsoap build.

## Security and operational review

- No new network exposure; Icecast remains bound to `127.0.0.1`.
- No secret handling changes.
- The explicit empty-library check preserves fail-fast behavior while making the cause visible in systemd logs.
- Station directories remain read directly by Liquidsoap; these changes only affect fallback playlist generation and metadata callback compatibility.

## Validation

After deploying:

```sh
sudo systemctl reset-failed liquidsoap-radio.service
sudo systemctl restart liquidsoap-radio.service
systemctl --no-pager status liquidsoap-radio.service
journalctl -u liquidsoap-radio.service -n 100 --no-pager
curl -fsS http://127.0.0.1:8000/status.xsl | grep -E 'Mount|stream|vaporwave|eurobeat'
```

If the media library is genuinely empty or unavailable, the service should fail with:

```text
radio: no supported audio files found under /mnt/media/music
```
