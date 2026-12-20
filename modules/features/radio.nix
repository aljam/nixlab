{
  lib,
  config,
  pkgs,
  mkSecret,
  ...
}:
let
  cfg = config.modules.features.radio;
  liquidsoapScript = config.sops.templates.liquidsoap-radio.path;
  icecastHostname = "radio.${config.networking.myDomain}";
  icecastBind = "127.0.0.1";

  # At 320 kbps, a 256 KiB burst is about 6.5 seconds of audio: enough to
  # prime a player without making car stereos wait for a large initial burst.
  # The larger queue gives slow listeners time to recover from a network stall.
  burstSize = 262144;
  queueSize = 8388608;

  stationTitle = label: "Derezzed Radio - ${label}";

  playlistScript = pkgs.writeShellScript "radio-generate-playlist" ''
    set -euo pipefail

    find ${cfg.musicDir} -type f \
      \( -iname '*.mp3' -o -iname '*.wav' -o -iname '*.flac' -o -iname '*.ogg' -o -iname '*.m4a' \) \
      | sort > /run/radio/all-music.m3u

    if [ "$(wc -l < /run/radio/all-music.m3u)" -eq 0 ]; then
      echo "radio: no supported audio files found under ${cfg.musicDir}" >&2
      exit 1
    fi
  '';

  fade =
    source:
    if cfg.crossfadeDuration > 0 then
      "crossfade(duration = ${toString cfg.crossfadeDuration}, ${source})"
    else
      source;

  # Decode and crossfade inside Liquidsoap's own buffer so a slow disk read or CPU
  # spike on one station cannot underrun the 320 kbps encoders (listeners hear
  # that as buffering). fallible = true lets mksafe still cover an empty playlist.
  liveSource = source: "mksafe(buffer(fallible = true, buffer = 5., max = 20., replay_metadata = true, ${fade source}))";

  stationOutputs = lib.concatStringsSep "\n" (
    lib.mapAttrsToList (name: directory: ''
      ${name}Stream = ${liveSource "playlist(\"${directory}\")"}
      ${name}Stream.on_metadata(
        synchronous = false,
        fun (m) -> publish("${name}", m)
      )

      output.icecast(
        %mp3(bitrate = 320),
        host = "127.0.0.1",
        port = 8000,
        mount = "/${name}",
        name = "${stationTitle name}",
        genre = "${name}",
        url = "https://${icecastHostname}/${name}",
        password = "${config.sops.placeholder.icecast_source_password}",
        send_icy_metadata = true,
        icy_metadata = ["song", "title", "artist", "album", "genre", "date", "dj"],
        ${name}Stream
      )
    '') cfg.stations
  );

  defaultOutput = ''
    defaultStream = ${liveSource "playlist(\"/run/radio/all-music.m3u\")"}
    defaultStream.on_metadata(
      synchronous = false,
      fun (m) -> publish("default", m)
    )

    output.icecast(
      %mp3(bitrate = 320),
      host = "127.0.0.1",
      port = 8000,
      mount = "/stream",
      name = "${stationTitle "All Music"}",
      genre = "All Music",
      url = "https://${icecastHostname}/stream",
      password = "${config.sops.placeholder.icecast_source_password}",
      send_icy_metadata = true,
      icy_metadata = ["song", "title", "artist", "album", "genre", "date", "dj"],
      defaultStream
    )
  '';

  radioOutputs = defaultOutput + (if cfg.stations == { } then "" else "\n${stationOutputs}");

  mkMount =
    { mount, label }:
    ''
      <mount>
        <mount-name>/${mount}</mount-name>
        <name>${stationTitle label}</name>
        <genre>${label}</genre>
        <url>https://${icecastHostname}/${mount}</url>
        <username>source</username>
        <password>${config.sops.placeholder.icecast_source_password}</password>
        <public>1</public>
        <burst-size>${toString burstSize}</burst-size>
        <charset>UTF-8</charset>
      </mount>
    '';

  icecastMounts = lib.concatStringsSep "\n" (
    [
      (mkMount {
        mount = "stream";
        label = "All Music";
      })
    ]
    ++ lib.mapAttrsToList (
      name: _:
      mkMount {
        mount = name;
        label = name;
      }
    ) cfg.stations
  );

  defaultCover = pkgs.runCommand "radio-default-cover.png" { } ''
    ${pkgs.librsvg}/bin/rsvg-convert \
      -w 512 -h 512 \
      ${./radio-default-cover.svg} \
      -o "$out"
  '';

  nowPlayingScript = pkgs.writeShellScript "radio-now-playing" ''
    set -euo pipefail

    station="''${RADIO_STATION:-default}"
    cover_dir="/run/radio/covers"
    cover_file="$cover_dir/current-''${station}.jpg"

    ${pkgs.coreutils}/bin/mkdir -p "$cover_dir"
    ${pkgs.coreutils}/bin/chmod 0755 "$cover_dir"

    cover_tmp=$(${pkgs.coreutils}/bin/mktemp "$cover_dir/.cover-''${station}.XXXXXX.jpg")
    cover_found=0

    if [[ -n "''${RADIO_FILENAME:-}" && -f "''${RADIO_FILENAME}" ]]; then
      if ${pkgs.ffmpeg}/bin/ffmpeg -nostdin -hide_banner -loglevel error -y \
        -i "''${RADIO_FILENAME}" \
        -map 0:v:0 -frames:v 1 -update 1 \
        "$cover_tmp"; then
        cover_found=1
      fi
    fi

    if [[ "$cover_found" -eq 0 && -n "''${RADIO_FILENAME:-}" ]]; then
      track_dir=$(${pkgs.coreutils}/bin/dirname -- "''${RADIO_FILENAME}")

      for candidate in cover.jpeg cover.jpg cover.png folder.jpeg folder.jpg folder.png; do
        if [[ -f "$track_dir/$candidate" ]]; then
          if ${pkgs.ffmpeg}/bin/ffmpeg -nostdin -hide_banner -loglevel error -y \
            -i "$track_dir/$candidate" \
            -map 0:v:0 -frames:v 1 -update 1 \
            "$cover_tmp"; then
            cover_found=1
            break
          fi
        fi
      done
    fi

    if [[ "$cover_found" -eq 0 ]]; then
      ${pkgs.ffmpeg}/bin/ffmpeg -nostdin -hide_banner -loglevel error -y \
        -i "${defaultCover}" \
        -map 0:v:0 -frames:v 1 -update 1 \
        "$cover_tmp"
    fi

    ${pkgs.coreutils}/bin/chmod 0644 "$cover_tmp"
    ${pkgs.coreutils}/bin/mv "$cover_tmp" "$cover_file"

    # Revision the artwork by its contents, not by the one-second mtime. The
    # browser and car media sessions can then cache an image without ever
    # reusing an old track's URL when the cover changes.
    cover_rev=$(${pkgs.coreutils}/bin/sha256sum "$cover_file" | ${pkgs.coreutils}/bin/cut -c1-16)
    artwork="https://${icecastHostname}/covers/current-''${station}.jpg?v=''${cover_rev}"

    tmp=$(${pkgs.coreutils}/bin/mktemp /run/radio/.now-playing.XXXXXX)

    ${pkgs.jq}/bin/jq -n \
      --arg artist "''${RADIO_ARTIST:-}" \
      --arg title "''${RADIO_TITLE:-}" \
      --arg album "''${RADIO_ALBUM:-}" \
      --arg dj "''${RADIO_DJ:-}" \
      --arg artwork "$artwork" \
      '{artist: $artist, title: $title, album: $album, dj: $dj, artwork: $artwork}' > "$tmp"

    ${pkgs.coreutils}/bin/chmod 0644 "$tmp"
    ${pkgs.coreutils}/bin/mv "$tmp" "/run/radio/now-playing-''${station}.json"

    old=$(${pkgs.coreutils}/bin/cat "/run/radio/recent-''${station}.json" 2>/dev/null || echo '[]')
    tmp=$(${pkgs.coreutils}/bin/mktemp /run/radio/.recent.XXXXXX)

    printf '%s' "$old" | ${pkgs.jq}/bin/jq --arg artist "''${RADIO_ARTIST:-}" --arg title "''${RADIO_TITLE:-}" '[{artist: $artist, title: $title}] as $new | if (.[0] // {}) == $new[0] then . else ($new + .)[0:5] end' > "$tmp"

    ${pkgs.coreutils}/bin/chmod 0644 "$tmp"
    ${pkgs.coreutils}/bin/mv "$tmp" "/run/radio/recent-''${station}.json"
  '';
in
{
  imports = [ ./media-storage.nix ];

  options.modules.features.radio = {
    enable = lib.mkEnableOption "Internet radio streaming stack";

    musicDir = lib.mkOption {
      type = lib.types.str;
      default = "/mnt/media/music";
      description = "Directory containing the radio music library.";
    };

    stations = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      example = {
        vaporwave = "/mnt/media/music/vaporwave";
        eurobeat = "/mnt/media/music/eurobeat";
      };
      description = ''
        Genre directories exposed as separate Icecast stations. Liquidsoap
        reads each directory directly; no static M3U playlist is required.
      '';
    };

    crossfadeDuration = lib.mkOption {
      type = lib.types.float;
      default = 3.0;
      description = "Seconds of crossfade between playlist tracks. 0 disables it.";
    };
  };

  config = lib.mkIf cfg.enable {
    users.groups.radio = { };

    users.users.icecast = {
      isSystemUser = true;
      group = "radio";
      description = "Icecast streaming server";
    };

    sops.secrets = {
      icecast_source_password = mkSecret {
        name = "icecast_source_password";
        sopsFile = ../../secrets/radio.yaml;
        owner = "icecast";
        group = "radio";
        restartUnits = [
          "icecast.service"
          "liquidsoap-radio.service"
        ];
      };

      # Only Icecast reads it; Liquidsoap uses the source password.
      icecast_admin_password = mkSecret {
        name = "icecast_admin_password";
        sopsFile = ../../secrets/radio.yaml;
        owner = "icecast";
        group = "radio";
        restartUnits = [ "icecast.service" ];
      };
    };

    sops.templates.liquidsoap-radio = {
      # The rendered path is stable, so without this a changed script never
      # restarts the running Liquidsoap.
      restartUnits = [ "liquidsoap-radio.service" ];
      content = ''
        # Tags can contain NUL or other control bytes, which process env vars
        # reject ("Invalid argument in create_process"). Strip them, and never
        # let one bad tag raise out of the metadata callback.
        # [[:cntrl:]] also matches the bytes 0x80-0x9f, which UTF-8 uses inside
        # multibyte characters, so match the control bytes explicitly. Liquidsoap
        # regexes have no \x escapes, hence base64.
        control_bytes = string.base64.decode("AAECAwQFBgcICgsMDQ4PEBESExQVFhcYGRobHB0eH38=")
        def clean(s) =
          s = string.replace(pattern="\t", fun (_) -> " ", s)
          string.replace(pattern="[#{control_bytes}]", fun (_) -> "", s)
        end

        def publish(station, m) =
          try
            ignore(
              process.run(
                env = [
                  ("RADIO_STATION", clean(station)),
                  ("RADIO_ARTIST", clean(m["artist"] ?? "")),
                  ("RADIO_TITLE", clean(m["title"] ?? "")),
                  ("RADIO_ALBUM", clean(m["album"] ?? "")),
                  ("RADIO_DJ", clean(m["dj"] ?? "")),
                  ("RADIO_FILENAME", clean(m["filename"] ?? ""))
                ],
              rwdirs = ["/run/radio"],
              "${nowPlayingScript}"
            )
            )
          catch _ do
            log("radio: now-playing update failed")
          end
        end

        ${radioOutputs}
      '';
      owner = "icecast";
      group = "radio";
      mode = "0440";
    };

    # Holds the admin password. Icecast gets it as a systemd credential, which
    # root reads, so the radio group (Liquidsoap) must not.
    sops.templates.icecast-xml = {
      owner = "root";
      group = "root";
      mode = "0400";
      content = ''
        <?xml version="1.0"?>
        <icecast>
          <hostname>${icecastHostname}</hostname>

          <authentication>
            <source-password>${config.sops.placeholder.icecast_source_password}</source-password>
            <admin-user>admin</admin-user>
            <admin-password>${config.sops.placeholder.icecast_admin_password}</admin-password>
          </authentication>

          <paths>
            <logdir>/var/log/icecast</logdir>
            <adminroot>${pkgs.icecast}/share/icecast/admin</adminroot>
            <webroot>${pkgs.icecast}/share/icecast/web</webroot>
            <alias source="/" dest="/status.xsl"/>
          </paths>

          <listen-socket>
            <port>8000</port>
            <bind-address>${icecastBind}</bind-address>
          </listen-socket>

          <limits>
            <queue-size>${toString queueSize}</queue-size>
          </limits>

          ${icecastMounts}

          <security>
            <chroot>0</chroot>
          </security>
        </icecast>
      '';
    };

    services.icecast = {
      enable = true;
      hostname = icecastHostname;
      listen.address = icecastBind;
      admin.password = "unused-by-rendered-icecast-config";
    };

    services.logrotate.settings.icecast = {
      enable = true;
      path = "/var/log/icecast/*.log";
      frequency = "weekly";
      rotate = 8;
      compress = true;
      delaycompress = true;
      missingok = true;
      notifempty = true;
      create = "0640 icecast radio";
      postrotate = "systemctl kill --signal=USR1 icecast.service || true";
    };

    systemd.services.icecast.serviceConfig = {
      LoadCredential = "icecast-xml:${config.sops.templates.icecast-xml.path}";
      ExecStart = lib.mkForce "${pkgs.icecast}/bin/icecast -c \${CREDENTIALS_DIRECTORY}/icecast-xml";
      RestrictAddressFamilies = [
        "AF_UNIX"
        "AF_INET"
        "AF_INET6"
      ];
    };

    roles.security.systemdHardenedServices = [
      "liquidsoap-radio"
      "icecast"
    ];

    systemd.services.liquidsoap-radio = {
      description = "Liquidsoap radio stream";
      wantedBy = [ "multi-user.target" ];
      after = [
        "sops-nix.service"
        "icecast.service"
      ];

      serviceConfig = {
        Type = "simple";
        Restart = "always";
        ExecStartPre = "${playlistScript}";
        ExecStart = "${pkgs.liquidsoap}/bin/liquidsoap ${liquidsoapScript}";

        DynamicUser = true;
        SupplementaryGroups = [
          "radio"
          "media"
        ];

        RuntimeDirectory = "radio";
        RuntimeDirectoryMode = "0755";
      };
    };

    assertions = [
      {
        assertion = config.services.icecast.listen.address == "127.0.0.1";
        message = "Icecast must remain bound to loopback; public access is provided by the local nginx front end.";
      }
      {
        assertion = burstSize < queueSize;
        message = "Icecast burst-size must be smaller than queue-size or listeners can be dropped during the initial burst.";
      }
    ];
  };
}
