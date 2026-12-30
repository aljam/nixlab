# Preserve security-relevant events across reboots while bounding local
# journal growth.
#
# Kernel audit events are collected by auditd; the persistent systemd journal
# retains them locally for operational investigation. Loki provides the
# fleet-wide, retention-managed log store.
{
  config,
  lib,
  ...
}:

{
  options.modules.features.audit-logging.enable =
    lib.mkEnableOption "kernel audit logging and a persistent journal";

  config = lib.mkIf config.modules.features.audit-logging.enable {
    security.audit.enable = true;
    security.auditd.enable = true;

    # With no rules the audit log stays nearly empty, which also makes the
    # AuditRecordsStale alert (host-baseline) unreliable. Keep this set small:
    # a broad execve rule would log every command of every sudo nixos-rebuild.
    security.audit.rules = [
      # Loading or unloading a kernel module.
      "-a always,exit -F arch=b64 -S init_module -S finit_module -S delete_module -k kmod"
      # Host keys and sshd drop-ins. Watching the directory is enough: the
      # files under /etc/ssh that NixOS manages are symlinks into the store.
      "-w /etc/ssh -p wa -k sshd-config"
    ];

    services.journald.settings.Journal = {
      Storage = "persistent";
      SystemMaxUse = "2G";
      KeepFree = "1G";
      MaxRetentionSec = "30day";
    };

    assertions = [
      {
        assertion = config.security.audit.enable;
        message = "Kernel audit events must remain enabled.";
      }
      {
        assertion = config.services.journald.settings.Journal.Storage == "persistent";
        message = "The systemd journal must persist across reboots.";
      }
    ];
  };
}
