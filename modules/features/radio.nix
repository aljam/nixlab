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
  # Only the local nginx front-end (radio-visualizer) talks to Icecast.
  icecastBind = "127.0.0.1";

  # A playlist file narrows playback to a curated subset of the music
  # library; when unset, Liquidsoap continues to play the whole library.
  radioSource =
    if cfg.playlistFile == null
    then cfg.musicDir
    else cfg.playlistFile;

  nowPlayingScript = pkgs.writeShellScript "radio-now-playing" ''
    set -euo pipefail

    tmp=$(${pkgs.coreutils}/bin/mktemp /run/radio/.now-playing.XXXXXX)

    ${pkgs.jq}/bin/jq -n \\
      --arg artist "''${RADIO_ARTIST:-}" \\
      --arg title "''${RADIO_TITLE:-}" \\
      --arg dj "''${RADIO_DJ:-}" \\
      '{artist: $artist, title: $title, dj: $dj}' > "$tmp"

    ${pkgs.coreutils}/bin/chmod 0644 "$tmp"
    ${pkgs.coreutils}/bin/mv "$tmp" /run/radio/now-playing.json

    # Keep the last 5 distinct tracks; a repeat of the latest entry is ignored.
    old=$(${pkgs.coreutils}/bin/cat /run/radio/recent.json 2>/dev/null || echo '[]')
    tmp=$(${pkgs.coreutils}/bin/mktemp /run/radio/.recent.XXXXXX)

    printf '%s' "$old" | ${pkgs.jq}/bin/jq \\
      --arg artist "''${RADIO_ARTIST:-}" \\
      --arg title "''${RADIO_TITLE:-}" \\
      '[{artist: $artist, title: $title}] as $new
       | if (.[0] // {}) == $new[0] then . else ($new + .)[0:5] end' > "$tmp"

    ${pkgs.coreutils}/bin/chmod 0644 "$tmp"
    ${pkgs.coreutils}/bin/mv "$tmp" /run/radio/recent.json
  '';
in
{
  # Declares the `media` group, which owns the music library.
  imports = [ ./media-storage.nix ];

  options.modules.features.radio = {
    enable = lib.mkEnableOption "Internet radio streaming stack";

    musicDir = lib.mkOption {
      type = lib.types.str;
      default = "/mnt/media/music";
      description = "Directory containing the radio music library.";
    };

    playlistFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "/mnt/media/music/playlists/vaporwave.m3u";
      description = ''
        Optional M3U playlist to stream instead of the entire music
        directory. The file must be readable by the `radio` group.
      '';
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
        def publish(m) =
          ignore(
            process.run(
              env = [
                ("RADIO_ARTIST", m["artist"] ?? ""),
                ("RADIO_TITLE", m["title"] ?? ""),
                ("RADIO_DJ", m["dj"] ?? "")
              ],
              rwdirs = ["/run/radio"],
              "${nowPlayingScript}"
            )
          )
        end

        radio = on_metadata(
          id = "radio-now-playing",
          mksafe(playlist("${radioSource}")),
          publish
        )

        output.icecast(
          %mp3(bitrate = 320),
          host = "127.0.0.1",
          port = 8000,
          mount = "stream",
          password = "${config.sops.placeholder.icecast_source_password}",
          radio
        )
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
          <!-- The public hostname is used for generated URLs; Icecast itself
               remains bound to loopback behind the local nginx front end. -->
          <hostname>${icecastHostname}</hostname>

          <authentication>
            <source-password>${config.sops.placeholder.icecast_source_password}</source-password>
            <!-- The admin interface is disabled; retain the secret only for
                 future operational use. -->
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

          <mount>
            <mount-name>/stream</mount-name>
            <username>source</username>
            <password>${config.sops.placeholder.icecast_source_password}</password>
            <public>1</public>
            <max-listeners>0</max-listeners>
            <burst-size>65536</burst-size>
          </mount>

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
      # Required by the upstream module, but its generated config is never
      # used: ExecStart below points at the SOPS-rendered icecast-xml instead.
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
      ExecStart = lib.mkForce "${pkgs.icecast}/bin/icecast -c \\${CREDENTIALS_DIRECTORY}/icecast-xml";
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
        ExecStart = "${pkgs.liquidsoap}/bin/liquidsoap ${liquidsoapScript}";

        # Liquidsoap decodes every file in the library, so it must not be
        # root. It reads the rendered script (`radio`), the selected playlist
        # or music directory (`media`), and sends the stream to Icecast on
        # loopback.
        DynamicUser = true;
        SupplementaryGroups = [
          "radio"
          "media"
        ];

        # The now-playing JSON is intentionally public stream metadata. It is
        # atomically replaced so nginx never observes a partially written file.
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
