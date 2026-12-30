# Every host that enables the power-profiles feature runs exactly one power
# manager: power-profiles-daemon, or system76-power on System76 hardware.
{
  pkgs,
  hosts,
}:
let
  inherit (pkgs) lib;

  check = condition: message: if condition then true else throw message;

  enabledHosts = lib.filterAttrs (
    _: host: host.config.modules.features.power-profiles.enable or false
  ) hosts;

  checks = [
    (check (enabledHosts != { }) "No host enables power-profiles.")
  ]
  ++ lib.mapAttrsToList (
    name: host:
    check (
      host.config.services.power-profiles-daemon.enable
      != host.config.hardware.system76.power-daemon.enable
    ) "${name} must run exactly one of power-profiles-daemon and system76-power."
  ) enabledHosts;
in
builtins.deepSeq checks pkgs.runCommand "power-profiles-config-check" { } ''
  touch $out
''
