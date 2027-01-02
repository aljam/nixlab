# Apply a conservative systemd sandbox baseline to selected long-running
# services. Service modules retain responsibility for service-specific
# filesystem access, identities, and compatibility exceptions.
#
# Systemd hardening policy:
#
# - `systemdHardenedServices` supplies a conservative, service-agnostic
#   baseline for services that can safely use it.
# - Service modules must declare only service-specific requirements:
#   runtime directories, sockets, devices, capabilities, users, and
#   documented exceptions.
# - Do not add a service to this list merely to compensate for a missing
#   service-local hardening setting.
# - Before adding a service, verify that it still starts, reads only its
#   intended secrets, and does not require broad filesystem or network access.
{ lib, config, ... }:
{
  options.modules.features.systemd-hardening.enable =
    lib.mkEnableOption "the conservative systemd sandbox baseline";

  options.roles.security.systemdHardenedServices = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    description = ''
      Systemd services that should receive the repository's conservative
      sandboxing baseline. Service-specific options may still override these
      defaults when required.
    '';
  };

  config = lib.mkIf config.modules.features.systemd-hardening.enable {
    assertions = [
      {
        # This module creates a systemd.services entry for every listed name,
        # so checking that the name exists can never fail. A real unit has
        # ExecStart. A misspelled name becomes an empty stub and fails here.
        assertion = lib.all (
          name:
          let
            execStart = config.systemd.services.${name}.serviceConfig.ExecStart or null;
          in
          execStart != null && execStart != "" && execStart != [ ]
        ) config.roles.security.systemdHardenedServices;
        message =
          let
            unknown = lib.filter (
              name:
              let
                execStart = config.systemd.services.${name}.serviceConfig.ExecStart or null;
              in
              execStart == null || execStart == "" || execStart == [ ]
            ) config.roles.security.systemdHardenedServices;
          in
          "systemdHardenedServices contains services that do not exist: ${lib.concatStringsSep ", " unknown}";
      }
    ];

    systemd.services = lib.listToAttrs (
      map (
        name:
        lib.nameValuePair name {
          serviceConfig = {
            NoNewPrivileges = lib.mkDefault true;
            PrivateTmp = lib.mkDefault true;
            ProtectHome = lib.mkDefault true;
            ProtectSystem = lib.mkDefault "strict";
            ProtectKernelTunables = lib.mkDefault true;
            ProtectKernelModules = lib.mkDefault true;
            ProtectControlGroups = lib.mkDefault true;
            RestrictSUIDSGID = lib.mkDefault true;
            LockPersonality = lib.mkDefault true;

            # Restrict interfaces that most long-running network services do
            # not need. Individual service modules may override a setting when
            # its workload legitimately requires broader access.
            PrivateDevices = lib.mkDefault true;
            ProtectClock = lib.mkDefault true;
            ProtectHostname = lib.mkDefault true;
            ProtectKernelLogs = lib.mkDefault true;
            ProtectProc = lib.mkDefault "invisible";
            ProcSubset = lib.mkDefault "pid";
            RestrictRealtime = lib.mkDefault true;
            UMask = lib.mkDefault "0077";
          };
        }
      ) config.roles.security.systemdHardenedServices
    );
  };
}
