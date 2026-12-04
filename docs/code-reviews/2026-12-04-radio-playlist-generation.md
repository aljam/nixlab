# Code review: radio playlist generation

## Scope

Fixes `liquidsoap-radio.service` failing in `ExecStartPre` when the all-music playlist generation pipeline produces no matches.

## Problem

The previous script used:

```sh
find ... | grep -E '\\.(mp3|wav|flac|ogg|m4a)$' | sort > /run/radio/all-music.m3u
```

With `set -euo pipefail`, GNU `grep` exits `1` when it finds no matching files. That makes the `ExecStartPre` control process fail before Liquidsoap starts, causing repeated restarts and eventually `start-limit-hit`.

## Change

- Filter supported audio extensions directly with `find` rather than relying on `grep`.
- Keep the generated playlist at `/run/radio/all-music.m3u`.
- Fail with an explicit diagnostic when no supported audio files are found.

## Security and operational review

- No new network exposure; Icecast remains bound to `127.0.0.1`.
- No secret handling changes.
- The explicit empty-library check preserves fail-fast behavior while making the cause visible in systemd logs.
- Station directories remain read directly by Liquidsoap; this change only makes the fallback all-music playlist generation deterministic.

## Validation

After deploying:

```sh
sudo systemctl reset-failed liquidsoap-radio.service
sudo systemctl restart liquidsoap-radio.service
systemctl --no-pager status liquidsoap-radio.service
journalctl -u liquidsoap-radio.service -n 100 --no-pager
curl -fsS http://127.0.0.1:8000/status.xsl | grep -E 'Mount|stream|vaporwave|eurobeat'
```

If the media library is genuinely empty or unavailable, the service should now fail with:

```text
radio: no supported audio files found under /mnt/media/music
```
