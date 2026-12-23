{
  config,
  lib,
  pkgs,
  ...
}:

let
  dashboard = pkgs.writeTextDir "backup-assurance.json" (
    builtins.readFile ./assets/backup-assurance.json
  );
in
{
  config = lib.mkIf config.modules.features.grafana.enable {
    services.grafana.provision.dashboards.settings.providers = [
      {
        name = "NixLab backup assurance";
        options = {
          path = dashboard;
          foldersFromFilesStructure = false;
        };
      }
    ];
  };
}
