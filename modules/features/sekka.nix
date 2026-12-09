{
  lib,
  inputs,
  config,
  pkgs,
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

    # Aizome's session launcher re-executes through $SHELL and uses POSIX
    # "$@" syntax. Fish cannot evaluate that, so use a POSIX shell for this
    # launcher only; interactive shells and other desktop sessions are
    # unaffected.
    environment.systemPackages = [
      (lib.hiPrio (
        pkgs.writeShellScriptBin "aizome-session" ''
          export SHELL=/bin/sh
          exec ${config.programs.aizome.package}/bin/aizome-session "$@"
        ''
      ))
    ];
  };
}
