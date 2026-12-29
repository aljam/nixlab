# Matrix RTC (LiveKit and lk-jwt-service).
#
# Exposure model:
# - HAProxy may reach the LiveKit API (7880) and JWT service (8081) through
#   `networking.proxyBackendPorts`.
# - The RTC TCP port and UDP media range are published directly because WebRTC
#   clients need them; they are intentionally outside the HAProxy model.
# - `livekit-jwt-env` supplies the shared LiveKit API secret to both containers.
# - lk-jwt-service >= 0.11.0 only runs as a Matrix application service. Synapse
#   (same host, see `matrix-synapse.nix`) loads a registration file rendered
#   from sops, and the container gets the same two tokens as environment
#   variables. See https://github.com/element-hq/lk-jwt-service/blob/main/docs/deployment.md
# - LiveKit state is ephemeral; no persistent volume is declared.
{
  config,
  lib,
  pkgs,
  mkSecret,
  ...
}:
let
  rtcDomain = "rtc.${config.networking.myDomain}";

  # Must match the `url` in Synapse's matrix_rtc.transports exactly. HAProxy
  # routes /rtc (client WebSocket) and /twirp (RoomService API) to LiveKit.
  rtcUrl = "wss://${rtcDomain}";

  hostIp = config.networking.servicesBindAddress;

  # Synapse's `server_name` (the domain part of user IDs), not a hostname.
  matrixServerName = config.services.matrix-synapse.settings.server_name;

  livekitConfig = pkgs.writeText "livekit.yaml" ''
    port: 7880
    rtc:
      tcp_port: 7881
      port_range_start: 50100
      port_range_end: 50200
      use_external_ip: true
    room:
      auto_create: false
  '';

  livekitTestToken = pkgs.writeShellApplication {
    name = "livekit-test-token";
    runtimeInputs = [ pkgs.livekit-cli ];
    text = ''
      set -euo pipefail
      secret_file="''${1:-${config.sops.secrets.livekit-jwt-env.path}}"
      secret="$(sed -n 's/^LIVEKIT_SECRET=//p' "$secret_file")"

      if [[ -z "$secret" ]]; then
        echo "LIVEKIT_SECRET not found in $secret_file" >&2
        exit 1
      fi

      # Keep the command on one line: Nix indented strings preserve
      # backslashes literally, which makes multi-line continuations invalid.
      exec lk token create --api-key matrixrtc --api-secret "$secret" --join --room connection-test --identity tester --valid-for 1h
    '';
  };

  containerRuntimeOptions = [
    "--log-driver=json-file"
    "--log-opt=max-size=10m"
    "--log-opt=max-file=3"
  ];
in
{
  networking.proxyBackendPorts = [
    7880
    8081
  ];

  networking.firewall.allowedUDPPortRanges = [
    {
      from = 50100;
      to = 50200;
    }
  ];

  environment.systemPackages = [ livekitTestToken ];

  sops.secrets = {
    livekit-jwt-env = mkSecret {
      name = "livekit-jwt-env";
      sopsFile = ../../secrets/matrix.yaml;
      owner = "root";
      group = "root";
      restartUnits = [
        "podman-livekit.service"
        "podman-lk-jwt-service.service"
      ];
    };

    # Application service tokens shared by Synapse and lk-jwt-service. Generate
    # each with `openssl rand -hex 32`. They are only read by sops-nix when it
    # renders the two templates below.
    livekit-as-token = mkSecret {
      name = "livekit-as-token";
      sopsFile = ../../secrets/matrix.yaml;
      owner = "matrix-synapse";
      group = "matrix-synapse";
      restartUnits = [
        "matrix-synapse.service"
        "podman-lk-jwt-service.service"
      ];
    };

    livekit-hs-token = mkSecret {
      name = "livekit-hs-token";
      sopsFile = ../../secrets/matrix.yaml;
      owner = "matrix-synapse";
      group = "matrix-synapse";
      restartUnits = [
        "matrix-synapse.service"
        "podman-lk-jwt-service.service"
      ];
    };
  };

  sops.templates = {
    # Application service registration, loaded by Synapse. `url` is null
    # because lk-jwt-service needs no room events. Requests under
    # /_matrix/{client,federation}/*/rtc/livekit/* are proxied to the service
    # on the host's published port.
    lk-jwt-service-registration = {
      owner = "matrix-synapse";
      group = "matrix-synapse";
      mode = "0400";
      restartUnits = [ "matrix-synapse.service" ];
      content = ''
        id: lk-jwt-service
        as_token: "${config.sops.placeholder.livekit-as-token}"
        hs_token: "${config.sops.placeholder.livekit-hs-token}"
        sender_localpart: _lk_jwt_service
        namespaces:
          users:
            - exclusive: false
              regex: ".*"
        url: null
        io.element.msc4502.scopes: ["urn:matrix:client:io.element.msc4502:rooms:is_joined"]
        io.element.msc4512.proxy_prefix: "rtc/livekit"
        io.element.msc4512.proxy_url: "http://${hostIp}:8081"
      '';
    };

    # The same two tokens for the container (read by podman as root).
    lk-jwt-service-as-env = {
      owner = "root";
      group = "root";
      mode = "0400";
      restartUnits = [ "podman-lk-jwt-service.service" ];
      content = ''
        LIVEKIT_AS_TOKEN=${config.sops.placeholder.livekit-as-token}
        LIVEKIT_HS_TOKEN=${config.sops.placeholder.livekit-hs-token}
      '';
    };
  };

  # Register lk-jwt-service with the Synapse that runs on this host and enable
  # the MSC4502 (membership look-ups) and MSC4512 (/rtc/livekit proxying)
  # features the registration relies on.
  services.matrix-synapse.settings = {
    app_service_config_files = [ config.sops.templates.lk-jwt-service-registration.path ];
    experimental_features = {
      msc4502_enabled = true;
      msc4512_enabled = true;
    };
  };

  assertions = [
    {
      assertion = config.services.matrix-synapse.enable;
      message = "matrix-rtc.nix registers lk-jwt-service with Synapse, so services.matrix-synapse must be enabled on the same host.";
    }

    {
      assertion = lib.any (transport: (transport.url or "") == rtcUrl) (
        config.services.matrix-synapse.settings.matrix_rtc.transports or [ ]
      );
      message = "LIVEKIT_URL must exactly match a Synapse matrix_rtc.transports url.";
    }
  ];

  virtualisation.oci-containers.containers = {
    livekit = {
      # Pinned by digest (KG-25). Renovate (renovate.json) opens a PR when a
      # new release or digest is published, and bumps this file and
      # .github/workflows/image-security.yml together. To bump by hand: pick a
      # release tag and copy its index digest from the registry, then change
      # both files.
      image = "docker.io/livekit/livekit-server:v1.14.1@sha256:d5156d09b1053fd51a11d4cb568031185813044ea6a93a19363705fa270b1b3c";
      autoStart = true;
      ports = [
        "${hostIp}:7880:7880"
        "7881:7881"
        "50100-50200:50100-50200/udp"
      ];
      environmentFiles = [ config.sops.secrets.livekit-jwt-env.path ];
      cmd = [
        "--config"
        "/etc/livekit/livekit.yaml"
      ];
      volumes = [ "${livekitConfig}:/etc/livekit/livekit.yaml:ro" ];
      extraOptions = containerRuntimeOptions ++ [
        "--cpus=2"
        "--memory=1g"
        "--pids-limit=256"
        "--stop-timeout=30"
        "--security-opt=no-new-privileges"
      ];
    };

    lk-jwt-service = {
      image = "ghcr.io/element-hq/lk-jwt-service:0.11.0@sha256:72fe4465669c0cd5ebd2ade5466f6d03737543b370fc9978c80088009765f037";
      autoStart = true;
      environment = {
        # Bind on the host interface only; HAProxy reaches this address.
        LIVEKIT_JWT_BIND = "${hostIp}:8081";
        LIVEKIT_URL = rtcUrl;
        LIVEKIT_KEY = "matrixrtc";
        # Required since 0.11.0 (application service mode only).
        LIVEKIT_HS_SERVER_NAME = matrixServerName;
        # Do not hairpin through the public proxy for .well-known discovery.
        LIVEKIT_CS_API_URL_OVERRIDES = "${matrixServerName}=http://${hostIp}:8008";
      };
      environmentFiles = [
        config.sops.secrets.livekit-jwt-env.path
        config.sops.templates.lk-jwt-service-as-env.path
      ];
      extraOptions = containerRuntimeOptions ++ [
        # Use the host network namespace so the OpenID/federation lookup uses
        # the host resolver and routes instead of the Podman bridge.
        "--network=host"
        "--cpus=0.5"
        "--memory=256m"
        "--pids-limit=64"
        "--stop-timeout=30"
        "--security-opt=no-new-privileges"
      ];
    };
  };
}
