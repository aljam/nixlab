{
  pkgs,
  inputs,
  ...
}:
{
  home.packages = [
    inputs.pulsemeeter.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];
}
