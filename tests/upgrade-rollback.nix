# Behaviour of the automatic upgrade rollback (modules/features/upgrade-rollback.nix).
#
# Static: the script passes shellcheck, and every host that enables the module
# is wired into nixos-upgrade (skip gate, prepare that cannot block an upgrade,
# check on success and failure) and watches sshd.
# Behavioural: runs the script against stubbed systemctl, nix-env, systemd-run
# and git from tests/fixtures/upgrade-rollback.
{ pkgs, hosts }:

let
  inherit (pkgs) lib;

  enabled = lib.filterAttrs (_: host: host.config.modules.features.upgrade-rollback.enable) hosts;

  wiringProblems = lib.concatLists (
    lib.mapAttrsToList (
      name: host:
      let
        upgrade = host.config.systemd.services.nixos-upgrade;
        units = host.config.modules.features.upgrade-rollback.criticalUnits;
        problem = ok: msg: lib.optional (!ok) "${name}: ${msg}";
      in
      problem (lib.hasSuffix " gate" upgrade.serviceConfig.ExecCondition) "nixos-upgrade has no skip gate"
      ++ problem (lib.hasPrefix "-" upgrade.serviceConfig.ExecStartPre) "prepare must not be able to block an upgrade"
      ++ problem (lib.elem "nixlab-upgrade-healthcheck.service" upgrade.unitConfig.OnSuccess) "no check after a successful upgrade"
      ++ problem (lib.elem "nixlab-upgrade-healthcheck.service" upgrade.unitConfig.OnFailure) "no check after a failed upgrade"
      ++ problem (lib.elem "sshd.service" units) "sshd.service is not a critical unit"
      # A host that sets criticalUnits replaces the derived list. Dropping sshd
      # or a UPS daemon by accident would leave the way back in, or the clean
      # shutdown, unchecked.
      ++ problem (
        !(host.config.power.ups.enable or false) || lib.elem "upsmon.service" units
      ) "upsmon.service is not a critical unit although the host runs NUT"
    ) enabled
  );
in
assert lib.assertMsg (enabled != { }) "no host enables modules.features.upgrade-rollback";
assert lib.assertMsg (wiringProblems == [ ]) (lib.concatStringsSep "; " wiringProblems);
pkgs.runCommand "upgrade-rollback"
  {
    nativeBuildInputs = [
      pkgs.bash
      pkgs.coreutils
      pkgs.gawk
      pkgs.gnugrep
      pkgs.shellcheck
      pkgs.util-linux
    ];
  }
  ''
    set -euo pipefail

    shellcheck --shell=bash ${../modules/features/upgrade-rollback.sh}
    SCRIPT=${../modules/features/upgrade-rollback.sh} bash ${./fixtures/upgrade-rollback/run.sh}
    touch $out
  ''
