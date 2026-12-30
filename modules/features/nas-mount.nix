# modules/features/nas-mount.nix
# NAS mount configuration with SOPS-managed CIFS credentials.
{
  config,
  lib,
  mkSecret,
  ...
}:
{
  options.modules.features.nas-mount.enable =
    lib.mkEnableOption "CIFS mount of the NAS share at /mnt/share";

  config = lib.mkIf config.modules.features.nas-mount.enable {
    fileSystems = {
      "/mnt/share" = {
        device = "//${config.networking.fleet.nas.ip}/share";
        fsType = "cifs";
        options = [
          "credentials=${config.sops.secrets.nas-credentials.path}"
          "vers=3.1.1"
          "uid=1000"
          "gid=1000"
          "file_mode=0644"
          "dir_mode=0755"
          "iocharset=utf8"
        ];
      };
    };

    # Exempt from a restart/reload consumer: this is a filesystem mount
    # credential. Restarting mounts automatically on credential rotation could
    # disrupt active workloads; remount manually after rotating credentials.
    sops.secrets.nas-credentials = mkSecret {
      name = "nas-credentials";
      sopsFile = ../../secrets/nas.yaml;
      owner = "root";
      group = "root";
    };
  };
}
