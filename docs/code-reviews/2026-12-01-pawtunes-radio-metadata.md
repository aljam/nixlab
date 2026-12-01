# Code review: PawTunes and structured radio metadata

## Scope

This change adds PawTunes as a self-hosted web radio player and gives the existing Butterchurn visualizer a structured now-playing overlay.

It intentionally keeps the existing architecture:

- Liquidsoap remains the stream and metadata source.
- Icecast remains loopback-only.
- nginx remains the local reverse proxy.
- Butterchurn remains responsible only for audio visualization.

## Changes

### PawTunes

`modules/features/pawtunes.nix` runs PawTunes as an OCI container.

- Container listens only on `127.0.0.1:8092`.
- nginx exposes it on the host service address and loopback at port `8091`.
- Configuration, locale, and data directories persist under `/var/lib/pawtunes`.
- HAProxy can forward public HTTPS traffic to the nginx backend on port `8091`.

### Now-playing metadata

Liquidsoap now calls a small helper on every metadata update.

The helper writes an atomically replaced JSON file:

```json
{
  "artist": "Artist",
  "title": "Title",
  "dj": "DJ Name"
}
```

nginx serves that file at `/now-playing.json` with `Cache-Control: no-store`.

The Butterchurn page polls it every five seconds and displays:

- `Artist — Title`
- `DJ: DJ Name`, when supplied

## Security review

- Icecast remains bound to `127.0.0.1`; no new direct public Icecast exposure is introduced.
- PawTunes binds only to loopback at the container boundary.
- The now-playing JSON contains public stream metadata only; it must not receive secrets, internal hostnames, or administrative data.
- The JSON is written through `mktemp` and an atomic `mv`, avoiding partially written responses.
- Liquidsoap metadata values are shell-quoted before reaching the helper.
- The `RuntimeDirectory` is world-traversable because nginx must read the generated JSON. Its contents remain limited to public now-playing data.

## Operational review

- DJ metadata is currently taken from the `dj` metadata field. A future DJ encoder or scheduling integration can populate it.
- If no DJ metadata is present, the visualizer omits the DJ line rather than displaying a misleading default.
- PawTunes uses a pinned-by-tag image, but `latest` is mutable. A later hardening pass should pin an immutable digest or build the image from a locked source.
- The visualizer polls rather than uses WebSocket/SSE. This is simpler and adequate for now-playing updates; it avoids adding another long-lived service.

## Validation

1. Rebuild the target host.
2. Confirm `pawtunes.service` is running and listening on `127.0.0.1:8092`.
3. Confirm nginx exposes PawTunes on `127.0.0.1:8091`.
4. Start the visualizer and verify audio playback.
5. Change tracks and verify `/now-playing.json` updates.
6. Verify the Butterchurn overlay updates without interrupting playback.
7. Confirm HAProxy can reach the PawTunes backend on port `8091`.

## Follow-ups

- Pin the PawTunes image by digest.
- Add a radio integration test covering the now-playing JSON endpoint.
- Add DJ/show metadata from a scheduler or DJ authentication system.
- Consider SSE if sub-second metadata updates become important.
