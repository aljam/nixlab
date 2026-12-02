# Code review: vaporwave and Eurobeat radio playlists

## Scope

Adds an optional `modules.features.radio.playlistFile` option. When set, Liquidsoap plays that M3U playlist; when unset, it retains the existing behavior of playing the configured music directory.

Adds example vaporwave and Eurobeat M3U playlists. Both contain placeholder paths only; operators must replace them with files present in their own media library.

## Design

- Keeps the existing Liquidsoap-to-loopback-Icecast architecture unchanged.
- Uses a single optional option rather than introducing a playlist-generation subsystem.
- Avoids committing copyrighted audio or real library paths.
- Preserves SOPS-managed Icecast credentials and the existing hardened Liquidsoap service.

## Security

- No new secrets are introduced.
- A selected playlist file must be readable by the existing `radio` group.
- Icecast remains bound to `127.0.0.1`; public access continues through nginx.
- The existing assertion enforcing loopback-only Icecast remains in place.

## Operational notes

Select one playlist in the radio host configuration:

```nix
modules.features.radio = {
  enable = true;
  playlistFile = "/mnt/media/music/playlists/vaporwave.m3u";
  # or
  # playlistFile = "/mnt/media/music/playlists/eurobeat.m3u";
};
```

Then deploy and verify:

```bash
nixos-rebuild test --flake .#<host>
systemctl status liquidsoap-radio.service
curl -fsS http://127.0.0.1:8000/status.xsl
```

## Rollback

Remove `playlistFile` from the host configuration, or revert this branch. The module then resumes streaming the entire `musicDir`.
