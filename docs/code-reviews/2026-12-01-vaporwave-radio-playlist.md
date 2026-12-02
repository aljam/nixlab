# Code review: vaporwave and Eurobeat radio stations

## Scope

Replaces fixed M3U playlists with directory-based radio stations. Liquidsoap reads `/mnt/media/music/vaporwave` and `/mnt/media/music/eurobeat` directly and exposes each as its own Icecast mount.

The Butterchurn visualizer gains a station dropdown. Selecting a station switches the audio stream and updates the downloadable M3U link for that station.

## Design

- `modules.features.radio.stations` maps station names to genre directories.
- Liquidsoap creates one Icecast output per station; no static M3U files are maintained.
- `/vaporwave` and `/eurobeat` are the stream mounts; `/vaporwave.m3u` and `/eurobeat.m3u` are downloadable playlists.
- `/stations.json` provides the available station names to the visualizer dropdown.
- When `stations` is empty, the module retains the prior single `/stream` behavior.

## Security

- No new secrets are introduced.
- Genre directories must remain readable by the existing `radio` group.
- Icecast remains bound to `127.0.0.1`; public access continues through nginx.
- The existing assertion enforcing loopback-only Icecast remains in place.

## Operational notes

Configure the stations in the radio host:

```nix
modules.features.radio = {
  enable = true;
  stations = {
    vaporwave = "/mnt/media/music/vaporwave";
    eurobeat = "/mnt/media/music/eurobeat";
  };
};
```

Deploy and verify:

```bash
nixos-rebuild test --flake .#<host>
systemctl status liquidsoap-radio.service
curl -fsS http://127.0.0.1:8000/status.xsl
curl -fsS https://radio.example.com/stations.json
```

## Rollback

Remove `stations` from the host configuration, or revert this branch. The module then resumes streaming the entire `musicDir` on `/stream`.
