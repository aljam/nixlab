# Checks the `deploy` and `deploy-plan` apps.
#
# Static: the refusal messages, the `deploy-rebuild switch` command, and that
# `deploy-plan` never connects to or switches a host.
# Behavioural: runs `deploy` against stubbed git, nix and ssh from
# tests/fixtures/deploy.
{
  pkgs,
  deployScript,
  deployPlanScript,
  deployHosts,
}:

let
  inherit (pkgs) lib;

  validRev = "0123456789abcdef0123456789abcdef01234567";
  otherRev = "fedcba9876543210fedcba9876543210fedcba98";
  hostList = lib.concatStringsSep " " deployHosts;
in
pkgs.runCommand "deploy-behavior" { } ''
  set -euo pipefail

  grep -F 'Refusing to deploy: Git working tree is dirty.' '${deployScript}' >/dev/null
  grep -F 'Refusing to deploy: unable to resolve a full commit SHA.' '${deployScript}' >/dev/null
  grep -F 'is not the tip of origin/main' '${deployScript}' >/dev/null
  grep -F 'deploy-rebuild switch' '${deployScript}' >/dev/null

  # deploy-plan must stay read-only: it may not connect to or switch any host.
  grep -F 'No hosts were connected to or switched.' '${deployPlanScript}' >/dev/null
  if grep -E 'ssh |deploy-rebuild' '${deployPlanScript}' >/dev/null; then
    echo "deploy-plan must not connect to hosts or invoke deploy-rebuild" >&2
    exit 1
  fi

  FIXTURE_DIR=${./fixtures/deploy} DEPLOY_SCRIPT=${deployScript} DEPLOY_HOSTS="${hostList}" VALID_REV=${validRev} OTHER_REV=${otherRev} bash ${./fixtures/deploy/run.sh}
  touch $out
''
