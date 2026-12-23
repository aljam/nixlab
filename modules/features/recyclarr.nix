# Recyclarr synchronizes TRaSH Guides quality profiles into the local Sonarr
# and Radarr instances. It is a scheduled CLI job with no web UI and does not
# listen on the network. API keys are loaded from secrets/media.yaml at runtime
# and are not copied into the Nix store.
{
  lib,
  config,
  mkSecret,
  ...
}:
let
  cfg = config.modules.features.recyclarr;
in
{
  options.modules.features.recyclarr.enable =
    lib.mkEnableOption "Recyclarr TRaSH Guides synchronization";

  config = lib.mkIf cfg.enable {
    roles.security.systemdHardenedServices = [ "recyclarr" ];

    sops.secrets = {
      radarr_api_key = mkSecret {
        name = "radarr_api_key";
        sopsFile = ../../secrets/media.yaml;
        owner = "recyclarr";
        group = "recyclarr";
        restartUnits = [ "recyclarr.service" ];
      };

      sonarr_api_key = mkSecret {
        name = "sonarr_api_key";
        sopsFile = ../../secrets/media.yaml;
        owner = "recyclarr";
        group = "recyclarr";
        restartUnits = [ "recyclarr.service" ];
      };
    };

    services.recyclarr = {
      enable = true;

      configuration = {
        radarr.radarr = {
          base_url = "http://127.0.0.1:7878";
          api_key._secret = config.sops.secrets.radarr_api_key.path;
          delete_old_custom_formats = true;
          quality_definition.type = "movie";
          quality_profiles = [
            {
              # HD Bluray + WEB
              trash_id = "d1d67249d3890e49bc12e275d989a7e9";
              reset_unmatched_scores.enabled = true;
            }
          ];
        };

        sonarr.sonarr = {
          base_url = "http://127.0.0.1:8989";
          api_key._secret = config.sops.secrets.sonarr_api_key.path;
          delete_old_custom_formats = true;
          quality_definition.type = "series";
          quality_profiles = [
            {
              # WEB-1080p
              trash_id = "72dae194fc92bf828f32cde7744e51a1";
              reset_unmatched_scores.enabled = true;
            }
          ];
        };
      };
    };

    systemd.services.recyclarr = {
      after = [
        "network-online.target"
        "sonarr.service"
        "radarr.service"
      ];
      wants = [
        "network-online.target"
        "sonarr.service"
        "radarr.service"
      ];
      serviceConfig.RestrictAddressFamilies = lib.mkForce [
        # systemd-resolved on r730xd uses a Unix socket for local DNS.
        "AF_UNIX"
        "AF_INET"
        "AF_INET6"
      ];
    };
  };
}
