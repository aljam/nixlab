# Cleanuparr download-queue cleaner for the *arr stack on r730xd.
#
# Current nixos-unstable packages cleanuparr 2.11.3 and does not yet
# include services.cleanuparr (NixOS/nixpkgs#593588). This module runs
# pkgs.cleanuparr with the same environment variables that module uses.
# The wrapped binary chdirs into the Nix store, so the config and log
# paths must be set explicitly. The UI listens on loopback only and is
# reached through the Kanidm forward-auth nginx (sso-forward-auth.nix).
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.features.cleanuparr;
  port = 11011;
  configDir = "/var/lib/cleanuparr";
  logsDir = "/var/log/cleanuparr";
in
{
  options.modules.features.cleanuparr.enable = lib.mkEnableOption "Cleanuparr download queue cleaner";

  config = lib.mkIf cfg.enable {
    networking.proxyBackendPorts = [ port ];

    users.groups.cleanuparr = { };
    users.users.cleanuparr = {
      isSystemUser = true;
      group = "cleanuparr";
      home = configDir;
    };

    roles.security.systemdHardenedServices = [ "cleanuparr" ];

    systemd.services.cleanuparr = {
      description = "Cleanuparr";
      after = [ "network.target" ];
      wantedBy = [ "multi-user.target" ];
      environment = {
        PORT = toString port;
        BIND_ADDRESS = "127.0.0.1";
        CLEANUPARR_CONFIG_PATH = configDir;
        CLEANUPARR_LOGS_PATH = logsDir;
      };
      serviceConfig = {
        User = "cleanuparr";
        Group = "cleanuparr";
        WorkingDirectory = configDir;
        ExecStart = lib.getExe pkgs.cleanuparr;
        StateDirectory = "cleanuparr";
        StateDirectoryMode = "0750";
        LogsDirectory = "cleanuparr";
        LogsDirectoryMode = "0750";
        Restart = "on-failure";
        ReadWritePaths = [
          configDir
          logsDir
        ];
      };
    };

    assertions = [
      {
        assertion = config.servarr.enable or false;
        message = "modules.features.cleanuparr requires servarr.enable because it connects to the local *arr stack.";
      }
      {
        assertion = config.modules.features.sso-forward-auth.enable or false;
        message = "modules.features.cleanuparr requires modules.features.sso-forward-auth.";
      }
      {
        assertion = (config.modules.features.sso-forward-auth.upstreams.cleanuparr or null) == port;
        message = "modules.features.sso-forward-auth.upstreams.cleanuparr must be ${toString port}.";
      }
      {
        assertion = config.systemd.services.cleanuparr.environment.BIND_ADDRESS == "127.0.0.1";
        message = "Cleanuparr must listen on loopback so only the Kanidm forward-auth nginx can reach it.";
      }
    ];
  };
}
