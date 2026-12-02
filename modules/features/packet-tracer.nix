{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.modules.features.packetTracer;

  packetTracerWrapper = pkgs.writeShellScriptBin "packet-tracer" ''
    set -euo pipefail

    binary="${cfg.installDir}/opt/pt/PacketTracer"

    if [[ ! -x "${'$'}binary" ]]; then
      echo "Packet Tracer is not installed at: ${'$'}binary" >&2
      echo "Download the official Linux .deb from Cisco Networking Academy, then run:" >&2
      echo "  mkdir -p ${cfg.installDir}" >&2
      echo "  ar x /path/to/CiscoPacketTracer*.deb -C /tmp/packet-tracer-deb" >&2
      echo "  tar -xf /tmp/packet-tracer-deb/data.tar.* -C ${cfg.installDir}" >&2
      exit 1
    fi

    exec ${pkgs.steam-run}/bin/steam-run "${'$'}binary" "${'$'}@"
  '';
in
{
  options.modules.features.packetTracer = {
    enable = lib.mkEnableOption "Cisco Packet Tracer FHS launcher";

    installDir = lib.mkOption {
      type = lib.types.str;
      default = "$HOME/.local/share/packet-tracer";
      description = ''
        Directory containing the extracted Packet Tracer .deb payload.
        The expected binary path is installDir + /opt/pt/PacketTracer.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [
      packetTracerWrapper
      pkgs.steam-run
    ];
  };
}
