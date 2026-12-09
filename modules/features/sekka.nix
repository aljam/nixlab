{
  lib,
  inputs,
  config,
  ...
}:
let
  cfg = config.features.sekka;
in
{
  imports = [ inputs.sekka.nixosModules.aizome ];

  options.features.sekka.enable = lib.mkEnableOption "Sekka Aizome desktop session";

  config = lib.mkIf cfg.enable {
    programs.aizome.enable = true;
  };
}
