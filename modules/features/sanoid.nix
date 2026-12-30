{
  config,
  lib,
  ...
}:
{
  options.modules.features.sanoid = {
    enable = lib.mkEnableOption "Sanoid automated ZFS snapshots and pruning";

    datasets = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          freeformType = lib.types.attrsOf lib.types.anything;
          options.useTemplate = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ "storage" ];
            description = "Sanoid templates applied to this dataset.";
          };
          options.recursive = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Snapshot child datasets recursively.";
          };
        }
      );
      default = { };
      description = ''
        ZFS datasets for Sanoid to snapshot and prune. Each value is passed
        to `services.sanoid.datasets`. `useTemplate` defaults to the storage
        template and `recursive` defaults to true.
      '';
    };
  };

  config = lib.mkIf config.modules.features.sanoid.enable {
    services.sanoid = {
      enable = true;
      interval = "*:0/15"; # Run snapshot checks every 15 minutes

      templates.storage = {
        hourly = 24;
        daily = 7;
        weekly = 4;
        monthly = 3;
        yearly = 0;
        autosnap = true;
        autoprune = true;
      };

      datasets = config.modules.features.sanoid.datasets;
    };

    systemd.services.sanoid.serviceConfig = {
      PrivateTmp = true;
      ProtectHome = true;
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectControlGroups = true;
      RestrictSUIDSGID = true;
      LockPersonality = true;

      ProtectClock = true;
      ProtectHostname = true;
      ProtectKernelLogs = true;
      RestrictRealtime = true;
    };

    assertions = [
      {
        assertion = config.services.sanoid.enable;
        message = "Sanoid must remain enabled for automated ZFS snapshots.";
      }

      {
        assertion =
          let
            template = config.services.sanoid.templates.storage;
          in
          template.autosnap && template.autoprune;
        message = "The Sanoid storage template must enable both snapshot creation and pruning.";
      }

      {
        assertion = lib.all (dataset: lib.elem "storage" (dataset.useTemplate or [ ])) (
          builtins.attrValues config.services.sanoid.datasets
        );
        message = "Every configured Sanoid dataset must use the storage retention template.";
      }
    ];
  };
}
