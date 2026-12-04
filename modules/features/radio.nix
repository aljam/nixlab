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

  # Icecast drops a listener that falls further behind than queue-size, and its
  # documentation says queue-size must be larger than burst-size or listener
  # connections can be aborted. In bytes, 1 MiB is about 26 s of 320 kbps audio
  # and 4 MiB about 105 s.
  burstSize = 1048576;
  queueSize = 4194304;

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

  # Crossfade between tracks before encoding so every listener hears the same mix.
  fade =
    source:
    if cfg.crossfadeDuration > 0 then
      "crossfade(duration = ${toString cfg.crossfadeDuration}, ${source})"
    else
      source;

  stationOutputs = lib.concatStringsSep "\n" (
    lib.mapAttrsToList (name: directory: ''
      ${name}Stream = mksafe(${fade "playlist(\"${directory}\")"})
      ${name}Stream.on_metadata(
        synchronous = false,
        fun (m) -> publish("${name}", m)
      )

      output.icecast(
        %mp3(bitrate = 320),
        host = "127.0.0.1",
        port = 8000,
        mount = "/${name}",
        name = "Derezzed Radio — ${name}",
        genre = "${name}",
        url = "https://${icecastHostname}/${name}",
        password = "${config.sops.placeholder.icecast_source_password}",
        ${name}Stream
      )
    '') cfg.stations
  );

  defaultOutput = ''
    defaultStream = mksafe(${fade "playlist(\"/run/radio/all-music.m3u\")"})
    defaultStream.on_metadata(
      synchronous = false,
      fun (m) -> publish("default", m)
    )

    output.icecast(
      %mp3(bitrate = 320),
      host = "127.0.0.1",
      port = 8000,
      mount = "/stream",
      name = "Derezzed Radio — All Music",
      genre = "All Music",
      url = "https://${icecastHostname}/stream",
      password = "${config.sops.placeholder.icecast_source_password}",
      defaultStream
    )
  '';

  radioOutputs = defaultOutput + (if cfg.stations == { } then "" else "\n${stationOutputs}");

  stationMounts = lib.concatStringsSep "\n" (
    lib.mapAttrsToList (name: _: ''
      <mount>
        <mount-name>/${name}</mount-name>
        <name>Derezzed Radio — ${name}</name>
        <genre>${name}</genre>
        <url>https://${icecastHostname}/${name}</url>
        <username>source</username>
        <password>${config.sops.placeholder.icecast_source_password}</password>
        <public>1</public>
        <burst-size>${toString burstSize}</burst-size>
      </mount>
    '') cfg.stations
  );

  defaultMount = ''
    <mount>
      <mount-name>/stream</mount-name>
      <name>Derezzed Radio — All Music</name>
      <genre>All Music</genre>
      <url>https://${icecastHostname}/stream</url>
      <username>source</username>
      <password>${config.sops.placeholder.icecast_source_password}</password>
      <public>1</public>
      <burst-size>${toString burstSize}</burst-size>
    </mount>
  '';

  icecastMounts = defaultMount + (if cfg.stations == { } then "" else "\n${stationMounts}");

  nowPlayingScript = pkgs.writeShellScript "radio-now-playing" ''
    set -euo pipefail

    station="''${RADIO_STATION:-default}"

    tmp=$(${pkgs.coreutils}/bin/mktemp /run/radio/.now-playing.XXXXXX)

    ${pkgs.jq}/bin/jq -n --arg artist "''${RADIO_ARTIST:-}" --arg title "''${RADIO_TITLE:-}" --arg dj "''${RADIO_DJ:-}" '{artist: $artist, title: $title, dj: $dj}' > "$tmp"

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

      icecast_admin_password = mkSecret {
        name = "icecast_admin_password";
        sopsFile = ../../secrets/radio.yaml;
        owner = "icecast";
        group = "radio";
        restartUnits = [
          "icecast.service"
          "liquidsoap-radio.service"
        ];
      };
    };

    sops.templates.liquidsoap-radio = {
      content = ''
        def publish(station, m) =
          ignore(
            process.run(
              env = [
                ("RADIO_STATION", station),
                ("RADIO_ARTIST", m["artist"] ?? ""),
                ("RADIO_TITLE", m["title"] ?? ""),
                ("RADIO_DJ", m["dj"] ?? "")
              ],
              rwdirs = ["/run/radio"],
              "${nowPlayingScript}"
            )
          )
        end

        ${radioOutputs}
      '';
      owner = "icecast";
      group = "radio";
      mode = "0440";
    };

    sops.templates.icecast-xml = {
      owner = "icecast";
      group = "radio";
      mode = "0440";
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
    };

    roles.security.systemdHardenedServices = [ "liquidsoap-radio" ];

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
    ];
  };
}
