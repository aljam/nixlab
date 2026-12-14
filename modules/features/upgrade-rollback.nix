# Automatic rollback of a bad nightly upgrade.
#
# nixos-upgrade.service switches the host to the tip of the upgrade branch at
# 04:00 and, today, nothing notices if that leaves the host broken. This module
# adds a health gate around it (the logic is in upgrade-rollback.sh):
#
#   before    nixos-upgrade ExecCondition: skip the upgrade while the branch tip
#             is the revision that was rolled back (no re-applying the same bad
#             revision every night; the mark drops itself when the branch moves).
#   start     ExecStartPre: if the critical units are healthy right now, record
#             the running system as known-good, and flag the upgrade as
#             unverified.
#   after     OnSuccess/OnFailure start nixlab-upgrade-healthcheck.service: wait
#             settleSeconds, then require every critical unit to be active
#             (retrying until timeoutSeconds). Pass: the new system becomes
#             known-good. Fail: mark its revision bad, move the system profile
#             back to known-good and switch to it; the unit then fails, which
#             the existing SystemdUnitFailed alert reports, and a Prometheus
#             alert stays up until the mark is cleared.
#   boot      the same check runs at boot, for an upgrade that was followed by
#             a reboot (allowReboot, or a manual reboot soon after) before it
#             was verified.
#
# Only upgrades started by nixos-upgrade are ever rolled back. Manual deploys
# (deploy-rebuild, nixos-rebuild) do not set the "unverified" flag, so they are
# left alone: an operator is watching those and can roll back by hand.
#
# Disabled by default. Enable it per host so the rollout is one host per pull
# request. The first upgrade after enabling it is not protected, because it is
# applied by the old nixos-upgrade unit; deploy the change by hand first.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.features.upgrade-rollback;
  svc = config.services;

  # Units that must be up on a working host, taken from what the host runs.
  # sshd and tailscaled are the way back in; the rest are the services the
  # host exists for. Only units that stay active (no plain oneshots).
  derivedUnits = lib.flatten [
    (lib.optional svc.openssh.enable "sshd.service")
    (lib.optional svc.tailscale.enable "tailscaled.service")
    (lib.optional svc.postgresql.enable "postgresql.service")
    (lib.optional svc.forgejo.enable "forgejo.service")
    (lib.optional svc.kanidm.server.enable "kanidm.service")
    (lib.optional svc.matrix-synapse.enable "matrix-synapse.service")
    (lib.optional svc.prometheus.enable "prometheus.service")
    (lib.optional svc.nginx.enable "nginx.service")
    (lib.optional svc.grafana.enable "grafana.service")
    (lib.optional svc.loki.enable "loki.service")
    (lib.optional svc.vaultwarden.enable "vaultwarden.service")
    (lib.optional svc.jellyfin.enable "jellyfin.service")
    (lib.optionals config.power.ups.enable (
      [ "upsmon.service" ] ++ lib.optional (config.power.ups.mode == "netserver") "upsd.service"
    ))
  ];

  # "github:owner/repo/ref" -> clone URL and ref, for the skip-until-it-moves check.
  upgradeFlake = lib.match "github:([^/]+)/([^/]+)/(.+)" (config.system.autoUpgrade.flake or "");

  tool = pkgs.writeShellApplication {
    name = "nixlab-upgrade-rollback";
    runtimeInputs = [
      config.nix.package
      config.systemd.package
      pkgs.coreutils
      pkgs.gawk
      pkgs.gitMinimal
      pkgs.util-linux
    ];
    runtimeEnv = {
      CRITICAL_UNITS = lib.concatStringsSep " " cfg.criticalUnits;
      SETTLE_SECONDS = toString cfg.settleSeconds;
      CHECK_TIMEOUT_SECONDS = toString cfg.timeoutSeconds;
      REMOTE_URL = "https://github.com/${lib.elemAt upgradeFlake 0}/${lib.elemAt upgradeFlake 1}.git";
      UPGRADE_REF = lib.elemAt upgradeFlake 2;
      ALLOW_REBOOT = lib.boolToString config.system.autoUpgrade.allowReboot;
      TEXTFILE = "${config.modules.features.node-exporter.textfileDirectory}/nixlab-upgrade-rollback.prom";
    };
    text = builtins.readFile ./upgrade-rollback.sh;
  };

  exe = lib.getExe tool;
  stateDir = "/var/lib/nixlab-upgrade-rollback";

  knownService =
    unit:
    lib.hasSuffix ".service" unit
    && lib.hasAttr (lib.removeSuffix ".service" unit) config.systemd.services;
in
{
  options.modules.features.upgrade-rollback = {
    enable = lib.mkEnableOption "automatic rollback of a nightly upgrade that leaves critical units down";

    criticalUnits = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = derivedUnits;
      defaultText = lib.literalMD "sshd, tailscaled, PostgreSQL, Forgejo, Kanidm, Synapse, Prometheus, nginx, Grafana, Loki, Vaultwarden, Jellyfin and the NUT daemons, for whichever of them the host runs";
      example = [
        "sshd.service"
        "tailscaled.service"
        "postgresql.service"
      ];
      description = ''
        Units that must be active after an upgrade. If any is down once the
        timeout has passed, the upgrade is rolled back. Every entry must be a
        long-running service: a oneshot that finishes and exits would look
        failed. A definition in a host configuration replaces the derived
        list, so repeat the units you want to keep.
      '';
    };

    settleSeconds = lib.mkOption {
      type = lib.types.ints.unsigned;
      default = 180;
      description = "How long to wait after the upgrade finishes (or after boot) before the first check, so services can restart and settle.";
    };

    timeoutSeconds = lib.mkOption {
      type = lib.types.ints.positive;
      default = 600;
      description = "After the settle wait, keep re-checking for this long. The upgrade is rolled back only if a critical unit is still down at the end.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = upgradeFlake != null;
        message = "modules.features.upgrade-rollback needs system.autoUpgrade.flake in the form github:owner/repo/ref.";
      }
      {
        assertion = cfg.criticalUnits != [ ];
        message = "modules.features.upgrade-rollback.criticalUnits is empty: every upgrade would pass. List at least sshd.service.";
      }
      {
        assertion = lib.all knownService cfg.criticalUnits;
        message = "modules.features.upgrade-rollback.criticalUnits names services that are not defined on this host (a typo would roll back every upgrade): ${
          lib.concatStringsSep ", " (lib.filter (unit: !knownService unit) cfg.criticalUnits)
        }";
      }
    ];

    environment.systemPackages = [ tool ];

    systemd.tmpfiles.rules = [ "d ${stateDir} 0700 root root - -" ];

    # The hooks into the upgrade. "-" on ExecStartPre: a failure there must
    # never stop an upgrade. ExecCondition exits 1 only to skip it on purpose.
    systemd.services.nixos-upgrade = {
      unitConfig = {
        OnSuccess = [ "nixlab-upgrade-healthcheck.service" ];
        OnFailure = [ "nixlab-upgrade-healthcheck.service" ];
      };
      serviceConfig = {
        ExecCondition = "${exe} gate";
        ExecStartPre = "-${exe} prepare";
      };
    };

    systemd.services.nixlab-upgrade-healthcheck = {
      description = "Verify the system after an automatic upgrade and roll back if it is unhealthy";
      wantedBy = [ "multi-user.target" ];
      after = [ "multi-user.target" ];
      # A switch must never restart or stop this unit halfway through a check
      # or a rollback.
      restartIfChanged = false;
      stopIfChanged = false;
      unitConfig.X-StopOnRemoval = false;
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${exe} check";
        # settle + retries + a rollback switch
        TimeoutStartSec = cfg.settleSeconds + cfg.timeoutSeconds + 900;
        # Root with the whole system visible: it runs switch-to-configuration
        # and nix-env, so most of the usual sandbox cannot apply.
        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectHome = true;
        LockPersonality = true;
      };
    };
  };
}
