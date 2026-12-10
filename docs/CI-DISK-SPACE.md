# CI runner disk exhaustion review

## Symptom

GitHub Actions failed while writing a runner diagnostic page:

```text
No space left on device : '/home/runner/actions-runner/cached/2.338.2/_diag/pages/...log'
```

The path is inside the GitHub-hosted runner itself. The failure therefore means the runner filesystem was already full, not that a repository path or Nix store path was misconfigured.

## Root cause

Nix builds on `ubuntu-latest` can consume more space than the image provides. The affected workflows either had no cleanup step or duplicated a partial cleanup step. `security.yml` runs `nix flake check` without cleanup, and `vm-tests.yml` builds full VM tests without cleanup. Once the disk fills, the runner cannot write logs or diagnostics, which obscures the original build failure.

## Change

- Add one composite action, `.github/actions/free-disk-space`, containing the existing cleanup commands.
- Remove unused preinstalled toolchains and Android, JVM, .NET, GHC, and hosted-toolcache content.
- Prune unused Docker images and containers.
- Vacuum the systemd journal to a small fixed size.
- Run the action after checkout and before Nix installation in every workflow that performs a Nix build.
- Replace the duplicated inline cleanup steps in `ci.yml` and `cache-warm.yml`.

## Safety

The action only targets fixed paths on an ephemeral GitHub-hosted runner. It does not touch the repository, the Nix store, user data, or any persistent host. Paths are passed as a Bash array after `--`, and the optional toolcache path is checked before use. All destructive commands are limited to disposable runner state.

## Validation

1. Open the draft pull request and let CI run.
2. Confirm the cleanup step reports increased free space with `df -h /`.
3. Confirm `nix flake check`, the host build matrix, and the VM tests complete without disk errors.
4. If a larger closure still exhausts the runner, move that job to a self-hosted runner or split the build matrix further. Do not add unverified third-party cleanup actions.

## Rollback

Revert the pull request. The workflow changes are isolated to cleanup steps and do not alter flake inputs, host configuration, secrets, or runtime services.
