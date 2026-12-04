{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.features.stickerpicker-sync;

  script = pkgs.runCommand "enable-stickerpicker" { } ''
    mkdir -p $out/bin
    cp ${../../scripts/enable-stickerpicker.py} $out/bin/enable-stickerpicker
    chmod +x $out/bin/enable-stickerpicker
  '';
in
{
  options.modules.features.stickerpicker-sync = {
    enable = lib.mkEnableOption "periodic sticker picker sync for all users";

    tokenFile = lib.mkOption {
      type = lib.types.path;
      description = "File containing the Synapse admin token (raw token, no MATRIX_TOKEN= prefix)";
    };

    interval = lib.mkOption {
      type = lib.types.str;
      default = "15min";
      description = "How often to run the sync (systemd OnUnitActiveSec format)";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.stickerpicker-sync = {
      description = "Sync Derezzed sticker picker to all Synapse users";
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];

      serviceConfig = {
        Type = "oneshot";
        LoadCredential = "matrix-admin-token:${cfg.tokenFile}";
        Environment = "MATRIX_TOKEN_FILE=%d/matrix-admin-token";
        ExecStart = "${pkgs.python3}/bin/python3 ${script}/bin/enable-stickerpicker";
        DynamicUser = true;
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
      };
    };

    systemd.timers.stickerpicker-sync = {
      description = "Periodically sync sticker picker to new users";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = "5min";
        OnUnitActiveSec = cfg.interval;
        Persistent = true;
      };
    };
  };
}
