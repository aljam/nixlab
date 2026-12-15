# Validate the public endpoint inventory consumed by edge-security checks
# and Prometheus Blackbox probes.
{
  pkgs ? import <nixpkgs> { },
  # Accepted to match the uniform `checks` interface used in flake.nix. The
  # endpoint inventory is host-independent, so this argument is unused.
  hosts ? { },
}:

let
  inherit (pkgs) lib;

  failures = (import ./lib/public-endpoints.nix { inherit lib; }).failures;

  failureReport = pkgs.writeText "public-endpoint-inventory-failures" (
    lib.concatStringsSep "\n" failures
  );
in
pkgs.runCommand "public-endpoint-inventory-checks"
  {
    inherit failureReport;
  }
  ''
    if [ -s "$failureReport" ]; then
      echo "Public endpoint inventory checks failed:" >&2
      cat "$failureReport" >&2
      exit 1
    fi

    touch "$out"
  ''
