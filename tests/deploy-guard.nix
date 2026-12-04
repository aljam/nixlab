{
  pkgs,
  deployScript,
  deployPlanScript,
}:

pkgs.runCommand "deploy-guard" { } ''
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

  touch "$out"
''
