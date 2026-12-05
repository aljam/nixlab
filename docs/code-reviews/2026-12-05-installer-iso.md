# Code review: recovery installer image (2026-12-05)

Revision reviewed: `ddf9afe` (`main`, "fix(opencode): disable the response-header timeout for Inkling (#975)").

Review order follows `AGENTS.md`: security first, then KISS, then DRY. One concern: the repository has no
installation media of its own, so a rebuild from bare metal starts from whatever ISO is at hand.

## Summary

| ID | Severity | Type | Title | Status |
| --- | --- | --- | --- | --- |
| F1 | LOW | Missing recovery tooling | No installer image that can build this flake | Fixed in this PR |

## F1. LOW: No installer that can build this flake

- Evidence: the stock NixOS minimal image leaves `nix-command` and `flakes` off, so
  `nix build .#nixosConfigurations.<host>.config.system.build.toplevel` fails on it until the operator passes
  `--extra-experimental-features` by hand. It already ships sshd, git, ZFS, smartmontools, nvme-cli, cryptsetup
  and vim, so nothing else is missing for recovery.
- Fix: `modules/installer/default.nix` imports `installation-cd-minimal.nix`, sets the host name and enables the
  two experimental features. `flake.nix` exposes the image as `packages.x86_64-linux.installer-iso`.

## Design decisions

- Security: the image holds no secrets, no SOPS recipients, no SSH keys and no host configuration. sshd behaves as in
  the stock image: the root password is empty, so nobody can log in remotely until the operator sets a password at
  the console. Embedding the operator key would duplicate `users/aljam/nixos.nix`; reading it from a host
  configuration would make the recovery image fail to build whenever a host fails to evaluate.
- KISS: no extra packages. `age`, `sops` and `gnupg` are not needed to install; the SOPS recovery drill runs on the
  operator machine ([Recovery](../RECOVERY.md#sops-recovery)).
- Isolation: the image is not in `nixosConfigurations`. A directory under `hosts/` was rejected because
  `scripts/check-sops-host-usage.py` treats every `hosts/<name>/` as a host and fails on unknown names. The module
  lives in `modules/installer/`, which `ci.yml` already watches.

## Validation

- `nix build .#installer-iso` builds a 1.5 GB image.
- `nix eval .#nixosConfigurations --apply builtins.attrNames` still lists only the five hosts, and
  `nix eval .#packages.x86_64-linux --apply builtins.attrNames` lists the two VM tests and `installer-iso`.
- `nix fmt` changes nothing.
- Not run: a full `nix flake check`, because evaluating all 50 checks exceeded the 8 GB of the review sandbox
  (CI runs it), and booting the image. See the PR description for the manual check.

## Rollback

Revert the squash commit. No host configuration changes.
