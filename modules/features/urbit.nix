{
  lib,
  config,
  pkg,
  ...
}:

{
  systemd.services.urbit = {
    description = "Aljam's Ship";
    after = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];
  
    serviceConfig = {
      User = "urbit";
      Group = "urbit";
      StateDirectory = "urbit";
      WorkingDirectory = "/var/lib/urbit";
      ExecStart = "/var/lib/urbit/hasdun-sartect/.run -b 127.0.0.1 --http-port 8181";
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
