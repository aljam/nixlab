# Every file in tests/ is a flake check, so adding a test no longer needs an
# edit to flake.nix (it used to list ~50 of them by hand in three shapes).
#
#   - Files in `vmTests` are NixOS test modules and go through runNixOSTest.
#   - Every other file is a function and is called with the subset of
#     { pkgs, lib, hosts, deployScript, deployPlanScript, deployHosts }
#     that it declares, so `{ pkgs }:` and `{ pkgs, hosts }:` both work.
{
  pkgs,
  lib,
  self,
  system,
  deployHosts,
}:
let
  vmTests = [
    "nix-gc-policy"
    "tailscale-health"
    "host-baseline"
    "deployment-freshness"
    "servarr-media-access"
    "nix-gc-observability"
    "drift-detection"
    "storage-capacity"
  ];

  # Not plain checks (and "default", this generator itself):
  #   firewall                 -> packages.firewall-isolation (slow, nightly VM job)
  #   runtime-isolation        -> parameterised, instantiated below
  #   audit-runtime-validation -> never registered in flake.nix before this change
  skipped = [
    "default" # this file
    "firewall"
    "runtime-isolation"
    "audit-runtime-validation"
  ];

  available = {
    inherit pkgs lib deployHosts;
    hosts = self.nixosConfigurations;
    deployScript = self.apps.${system}.deploy.program;
    deployPlanScript = self.apps.${system}.deploy-plan.program;
  };

  names = lib.pipe (builtins.readDir ./.) [
    (lib.filterAttrs (name: type: type == "regular" && lib.hasSuffix ".nix" name))
    builtins.attrNames
    (map (lib.removeSuffix ".nix"))
    (lib.filter (name: !(lib.elem name skipped)))
  ];

  mkCheck =
    name:
    let
      file = ./. + "/${name}.nix";
    in
    if lib.elem name vmTests then
      pkgs.testers.runNixOSTest file
    else
      let
        fn = import file;
      in
      fn (lib.intersectAttrs (lib.functionArgs fn) available);

  runtimeIsolation = test: import ./runtime-isolation.nix { inherit pkgs test; };
in
lib.genAttrs names mkCheck
// {
  monitoring-health = runtimeIsolation "monitoring-health";
  postgresql-auth = runtimeIsolation "postgresql-auth";
}
