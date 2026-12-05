{
  config,
  lib,
  inputs,
  pkgs,
  ...
}:

{
  options.modules.features.nixAliasBrowser.enable =
    lib.mkEnableOption "nix-alias-browser";

  config = lib.mkIf config.modules.features.nixAliasBrowser.enable {
    environment.systemPackages = [
      inputs.nix-alias-browser.packages.${pkgs.stdenv.hostPlatform.system}.default
    ];
  };
}
