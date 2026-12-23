{
  lib,
  config,
  inputs,
  ...
}:
let
  cfg = config.modules.features.urbit;
in
{
  options.modules.features.urbit.enable = lib.mkEnableOption "Urbit ship";

  config = lib.mkIf cfg.enable {
    networking.proxyBackendPorts = [ 8181 ];

    # Shared sandbox baseline (modules/features/systemd-hardening.nix).
    roles.security.systemdHardenedServices = [ "urbit" ];

    users.users.urbit = {
      isSystemUser = true;
      group = "urbit";
      home = "/var/lib/urbit";
      createHome = true;
      description = "Urbit ship service user";
    };

    users.groups.urbit = { };

    systemd.services.urbit = {
      description = "Aljam's Ship";
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      wantedBy = [ "multi-user.target" ];

      serviceConfig = {
        Type = "simple";
        User = "urbit";
        Group = "urbit";
        StateDirectory = "urbit";
        WorkingDirectory = "/var/lib/urbit";
        ExecStart = "${lib.getExe inputs.jonabron.packages.x86_64-linux.urbit} -t --loom 33 -b ${config.networking.servicesBindAddress} --http-port 8181 /var/lib/urbit/hasdun-sartec";
        Restart = "on-failure";
        RestartSec = 10;

        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        ReadWritePaths = [ "/var/lib/urbit" ];
        CapabilityBoundingSet = [ "" ];
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
          "AF_UNIX"
          "AF_NETLINK"
        ];
        RestrictNamespaces = true;
        SystemCallArchitectures = "native";
      };
    };
  };
}
