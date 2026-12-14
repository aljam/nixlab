# Operator-push deploys. Moved verbatim from flake.nix. Semantics are unchanged:
# clean tree, HEAD must equal origin/main, flake checks, then
# `ssh deploy@host deploy-rebuild switch <rev>`; each host re-verifies the rev
# against origin/main (modules/features/deploy-user.nix).
{
  pkgs,
  lib,
  deployHosts,
}:
let
  # Guard shared by every deploy app: refuse to continue unless the working
  # tree is clean and HEAD is the tip of origin/main, run the flake checks,
  # and resolve the target hosts into `hosts` (default: all deploy hosts).
  deployPreflight = ''
    set -euo pipefail
    export PATH="${lib.makeBinPath [ pkgs.nix-output-monitor ]}:$PATH"

    deployKey="''${NIXLAB_DEPLOY_KEY:-$HOME/.ssh/nixlab_deploy}"
    deployTargets=(${lib.concatStringsSep " " deployHosts})

    if [[ -n "$(git status --porcelain)" ]]; then
      echo "Refusing to deploy: Git working tree is dirty." >&2
      echo "Commit or stash changes, then retry." >&2
      exit 1
    fi

    rev="$(git rev-parse HEAD)"

    if [[ ! "$rev" =~ ^[0-9a-f]{40}$ ]]; then
      echo "Refusing to deploy: unable to resolve a full commit SHA." >&2
      echo "Commit or stash changes, then retry." >&2
      exit 1
    fi

    git fetch --quiet origin
    if [[ "$rev" != "$(git rev-parse origin/main)" ]]; then
      echo "Refusing to deploy: HEAD ($rev) is not the tip of origin/main" >&2
      exit 1
    fi

    echo "==> Running flake checks"
    nom flake --extra-experimental-features 'nix-command flakes' check --show-trace

    hosts=("$@")
    if (( ''${#hosts[@]} == 0 )); then
      hosts=("''${deployTargets[@]}")
    fi
  '';
in
{
  deploy = {
    type = "app";
    meta.description = "Deploy a pushed revision of this flake to one or more hosts.";
    program = "${pkgs.writeShellScript "deploy-all" ''
      ${deployPreflight}
      for host in "''${hosts[@]}"; do
        echo "==> Deploying ''${host} @ ''${rev}"
        # The host builds remotely; show its output through nom (pipefail keeps ssh failures failing).
        ssh -i "$deployKey" -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=10 "deploy@''${host}" "deploy-rebuild switch ''${rev}" 2>&1 | nom
      done
    ''}";
  };

  deploy-plan = {
    type = "app";
    meta.description = "Validate and print the hosts that deploy would target without connecting or switching.";
    program = "${pkgs.writeShellScript "deploy-plan" ''
      ${deployPreflight}
      echo "==> Deployment plan"
      echo "Revision: ''${rev}"
      echo "Hosts:"
      for host in "''${hosts[@]}"; do
        echo "  - $host"
      done
      echo "No hosts were connected to or switched."
    ''}";
  };
}
