{
  lib,
  config,
  inputs,
  ...
}:

{
  networking.proxyBackendPorts = [ 8181 ];

  environment.systemPackages = [
    inputs.jonabron.packages.x86_64-linux.lookinglass
  ];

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
      ExecStart = "${lib.getExe inputs.jonabron.packages.x86_64-linux.urbit} -t -b 0.0.0.0 --http-port 8181 /var/lib/urbit/hasdun-sartec";
      Restart = "on-failure";
      RestartSec = 10;

      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      ReadWritePaths = [ "/var/lib/urbit" ];
    };
  };
}
