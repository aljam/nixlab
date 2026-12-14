# Matrix RTC (LiveKit and lk-jwt-service).
#
# Exposure model:
# - HAProxy may reach the LiveKit API (7880) and JWT service (8081) through
#   `networking.proxyBackendPorts`.
# - The RTC TCP port and UDP media range are published directly because WebRTC
#   clients need them; they are intentionally outside the HAProxy model.
# - `livekit-jwt-env` supplies the shared LiveKit API secret to both containers.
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

  hostIp = config.networking.servicesBindAddress;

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
        "livekit.service"
        "lk-jwt-service.service"
      ];
    };
  };

  virtualisation.oci-containers.containers = {
    livekit = {
      # Pinned by digest (KG-25). To update: pick a release tag and copy its
      # index digest from the registry, then bump both here and in
      # .github/workflows/image-security.yml.
      image = "docker.io/livekit/livekit-server:v1.14.0@sha256:b0d5e14b41154c43a4b0128f58f82be2aa2ed1eaddbc4bb9aec2913b4fc23df2";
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
      ports = [ "${hostIp}:8081:8081" ];
      environment = {
        LIVEKIT_JWT_BIND = ":8081";
        LIVEKIT_URL = "wss://${rtcDomain}";
        LIVEKIT_KEY = "matrixrtc";
      };
      environmentFiles = [ config.sops.secrets.livekit-jwt-env.path ];
      extraOptions = containerRuntimeOptions ++ [
        "--add-host=matrix.derezzed.info:${config.networking.fleet.proxy.ip}"
        "--cpus=0.5"
        "--memory=256m"
        "--pids-limit=64"
        "--stop-timeout=30"
        "--security-opt=no-new-privileges"
      ];
    };
  };
}
