# Code review: radio metadata for external players and UTF-8 titles

## Scope

Make the radio show the station name and the current track correctly in players outside the web page: KDE Connect on the desktop, a phone passing metadata to a Bluetooth car stereo, and any player that opens the downloadable `.m3u` files. Foreign-language titles must display as real characters, never as numeric codes.

Review lens, in order: security, KISS, DRY.

## Problems

### 1. Non-Latin-1 track titles reach players as numeric entities

For MP3 mounts Icecast [assumes Latin-1 metadata unless the mount sets a charset](https://icecast.org/docs/icecast-2.4.1/config-file.html). Liquidsoap sends metadata as [UTF-8 by default](https://www.liquidsoap.info/doc-dev/icecast.html). None of the four mounts in `modules/features/radio.nix` set a charset, so the in-stream `StreamTitle` that every player reads was wrong:

| Track tag | `StreamTitle` before |
| --- | --- |
| `ネオンライト` (Japanese) | `&#12493;&#12458;&#12531;...` numeric entities |
| `Café del Mar` | single Latin-1 byte `0xE9`, which is invalid UTF-8 and shows as a replacement character in UTF-8 clients |

Vaporwave and maidcore libraries are full of Japanese titles, so this is the common case, not an edge case.

### 2. Stream names contain a non-ASCII em dash

Station names such as `Derezzed Radio — vaporwave` are sent in `icy-name` HTTP headers. ICY has no charset, and [RFC 9110 section 5.5](https://www.rfc-editor.org/rfc/rfc9110.html#section-5.5) says field values should be limited to visible US-ASCII. Players that decode headers as Latin-1 show the em dash as three garbage characters. The same name was copied into four places in `radio.nix` and two in `radio-visualizer.nix`.

### 3. The web page gave OS media controls nothing to show

`radio-visualizer.html` registered play and pause handlers for the Media Session API but never set `navigator.mediaSession.metadata`. KDE Connect reads the browser's media session over MPRIS, and a phone hands it to the car over Bluetooth, so neither had a station or track name from the page.

### 4. Playlists were minimal

Each `.m3u` had one `#EXTINF` line with the em dash and no playlist name. The per-station and all-music playlists were written as two separate copies of the same template.

## Changes

### Stream metadata (restarts Icecast and Liquidsoap) — #PR1

`modules/features/radio.nix` only.

- Every mount sets `<charset>UTF-8</charset>`, matching what Liquidsoap sends.
- Station names use an ASCII hyphen: `Derezzed Radio - vaporwave`, `Derezzed Radio - All Music`. One `stationTitle` function feeds both Liquidsoap and Icecast.
- The two copies of the mount XML become one `mkMount` function, so the charset is stated once.

The rendered Icecast and Liquidsoap templates differ from before only by the new names and four `<charset>` lines.

### Playlists and media session (static, no service restart) — #PR2

- `mkPlaylist` in `radio-visualizer.nix` builds every `.m3u` from one template: `#EXTM3U`, `#PLAYLIST:<name>`, `#EXTINF:-1,<name>`, then the stream URL. The title is ASCII and identical to the Icecast name. [VLC splits an `Artist - Title` entry at the hyphen](https://github.com/videolan/vlc/blob/master/modules/demux/playlist/m3u.c), so it shows artist `Derezzed Radio` and title `vaporwave` until the stream's own title arrives. VLC also reads `#PLAYLIST`. Other directives such as `#EXTGENRE` are not read by VLC, so they are left out.
- The page sets `MediaMetadata` from the same now-playing JSON it already polls: title is the track, artist is the artist, album is `Derezzed Radio - <station>`. It falls back to the station name when a field is empty and only updates when the values change, so the 5 s poll does not refresh the OS notification.

## Not changed

- Cover art: there is no image asset in the repo. Players show their default icon.
- Next and previous buttons on car stereos do nothing. They could be mapped to station switching later.
- Tags in the library itself. Liquidsoap decodes them through ffmpeg; files with mis-tagged encodings (Shift-JIS written as Latin-1, for example) will still show wrongly and need retagging.

## Security and operational review

- No new ports, services, listeners or firewall changes. Icecast stays bound to `127.0.0.1`.
- No secret handling changes. The source password still comes from the sops placeholders.
- Metadata is rendered with `textContent` and the Media Session API, so a malicious tag cannot inject markup into the page. The now-playing JSON is built with `jq --arg`, which escapes values.
- The stream URL in each playlist is unchanged, so playlists users already saved keep working. Only the displayed names change.
- Deploying the stream change restarts Icecast and Liquidsoap, which drops listeners briefly. The player from #947 reconnects on its own. The playlist and page change only reloads nginx.

## Validation

All stream tests used Icecast 2.5.0 and Liquidsoap 2.4.6 (the versions this flake pins), the rendered production `icecast-xml` and `liquidsoap-radio` templates with only the secret placeholders replaced, the production now-playing script, and MP3 files tagged with Japanese, Cyrillic and accented text.

| Check | Before | After |
| --- | --- | --- |
| `StreamTitle` for Japanese tags | numeric entities | valid UTF-8 `マッキントッシュ・プラス - ネオンライト` |
| `StreamTitle` for `Café del Mar` | Latin-1 byte `0xE9` | UTF-8 `Caf\xc3\xa9` |
| Cyrillic tags on `eurobeat` and `/stream` | not tested | valid UTF-8 |
| `icy-name` header | `Derezzed Radio — vaporwave` (UTF-8 em dash) | `Derezzed Radio - vaporwave` |
| `now-playing-*.json` | not affected | valid UTF-8 for all four mounts |

Headless Chromium 158 against that stack, switching stations through the page: the track line and `navigator.mediaSession.metadata` both showed `マッキントッシュ・プラス / ネオンライト / Derezzed Radio - vaporwave`, `Группа / Дискотека / Derezzed Radio - eurobeat`, and `S3RL & Friends / メイド 2 (Remix) / Derezzed Radio - maidcore`, with the all-music album reading `Derezzed Radio - All Music`. The metadata object stayed unchanged across 11 s of polling.

The rendered playlists for `vaporwave`, `maidcore` and `all-music` match the format above. `nix fmt` made no changes, `nix flake check --no-build` passed on both branches, and the `r730xd` toplevel derivation evaluates. Nothing was built for or deployed to `r730xd`.

Limits: I could not test MPRIS, KDE Connect or a real car stereo from this sandbox. The platform mapping from Media Session to those targets is the standard browser behavior, not something verified here. The pfSense HAProxy layer is outside this repository.

After deploying:

```sh
curl -s -m 8 -H 'Icy-MetaData: 1' http://127.0.0.1:8000/vaporwave | head -c 400000 \
  | grep -a -o "StreamTitle='[^']*'" | sort -u
curl -s -m 3 -D - -o /dev/null http://127.0.0.1:8000/vaporwave | grep -i icy-name
```

Titles should print as real characters with no `&#` sequences, and `icy-name` should read `Derezzed Radio - vaporwave`.
