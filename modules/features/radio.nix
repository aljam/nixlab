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

  nowPlayingScript = pkgs.writeShellScript "radio-now-playing" ''
    set -euo pipefail

    tmp=$(${pkgs.coreutils}/bin/mktemp /run/radio/.now-playing.XXXXXX)

    ${pkgs.jq}/bin/jq -n \
      --arg artist "''${RADIO_ARTIST:-}" \
      --arg title "''${RADIO_TITLE:-}" \
      --arg dj "''${RADIO_DJ:-}" \
      '{artist: $artist, title: $title, dj: $dj}' > "$tmp"

    ${pkgs.coreutils}/bin/chmod 0644 "$tmp"
    ${pkgs.coreutils}/bin/mv "$tmp" /run/radio/now-playing.json
  '';

  recentScript = pkgs.writeShellScript "radio-recent" ''
    set -euo pipefail

    tmp=$(${pkgs.coreutils}/bin/mktemp /run/radio/.recent.XXXXXX)

    # Prepend the new track, keep only the last 5.
    ${pkgs.jq}/bin/jq -n \
      --arg artist "''${RADIO_ARTIST:-}" \
      --arg title "''${RADIO_TITLE:-}" \
      --argjson history "''${RADIO_HISTORY:-[]}" \
      '[{artist: $artist, title: $title}] + $history | .[0:5]' > "$tmp"

    ${pkgs.coreutils}/bin/chmod 0644 "$tmp"
    ${pkgs.coreutils}/bin/mv "$tmp" /run/radio/recent.json
  '';

  nextScript = pkgs.writeShellScript "radio-next" ''
    set -euo pipefail

    tmp=$(${pkgs.coreutils}/bin/mktemp /run/radio/.next.XXXXXX)

    ${pkgs.jq}/bin/jq -n \
      --arg artist "''${RADIO_ARTIST:-}" \
      --arg title "''${RADIO_TITLE:-}" \
      '{artist: $artist, title: $title}' > "$tmp"

    ${pkgs.coreutils}/bin/chmod 0644 "$tmp"
    ${pkgs.coreutils}/bin/mv "$tmp" /run/radio/next.json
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

        def logRecent(m) =
          ignore(
            process.run(
              env = [
                ("RADIO_ARTIST", m["artist"] ?? ""),
                ("RADIO_TITLE", m["title"] ?? "")
              ],
              rwdirs = ["/run/radio"],
              "${recentScript}"
            )
          )
        end

        def logNext(m) =
          ignore(
            process.run(
              env = [
                ("RADIO_ARTIST", m["artist"] ?? ""),
                ("RADIO_TITLE", m["title"] ?? "")
              ],
              rwdirs = ["/run/radio"],
              "${nextScript}"
            )
          )
        end

        radio = on_metadata(
          id = "radio-now-playing",
          mksafe(playlist(
            "${cfg.musicDir}",
            check_next = logNext
          )),
          publish
        )

        radio = on_track(
          id = "radio-recent",
          radio,
          logRecent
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
        ExecStart = "${pkgs.liquidsoap}/bin/liquidsoap ${liquidsoapScript}";

        # Liquidsoap decodes every file in the library, so it must not be
        # root. It reads the rendered script (`radio`) and the music
        # (`media`) and sends the stream to Icecast on loopback.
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
