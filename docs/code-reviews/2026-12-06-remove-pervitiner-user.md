# Remove the `pervitiner` user

## Scope

Remove the `pervitiner` account and its Home Manager configuration from `r730`.

## Changes

- Remove the `users/pervitiner/nixos.nix` import from `hosts/r730/configuration.nix`.
- Remove the `home-manager.users.pervitiner` assignment from `hosts/r730/configuration.nix`.
- Delete `users/pervitiner/nixos.nix` and `users/pervitiner/home.nix`.

## Security review

The account was in `wheel`, so its removal eliminates an SSH-login and potential sudo path on `r730`. The repository already documented that the account had no password hash, which made sudo unusable under the password-required sudo policy.

No SOPS secret is declared specifically for `pervitiner`, so no secret recipient change is included in this pull request.

## Deployment and cleanup

After deployment, NixOS removes the declared account because `users.mutableUsers = false`. The prior home directory is not deleted automatically.

If the account is no longer needed on `r730`, remove its remaining home directory manually after confirming no needed data remains:

```bash
sudo rm -rf /home/pervitiner
```

## Follow-up

Documentation still refers to `pervitiner` in `docs/USER-MANAGEMENT.md`, `docs/SECURITY.md`, `docs/KNOWN-GAPS.md` (KG-33), `docs/ARCHITECTURE.md`, `docs/hosts/r730.md`, and `docs/GETTING-STARTED.md`. Clean those references in a separate documentation-only change after this removal is confirmed.
