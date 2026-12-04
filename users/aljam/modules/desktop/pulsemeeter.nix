{
  pkgs,
  inputs,
  ...
}:
{
  home.packages = [
    inputs.pulsemeeter.packages.${pkgs.system}.default
  ];
}
