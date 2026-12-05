# Nix store hygiene

## Applies to

Nix store growth on a host, filesystem alerts caused by `/nix`, and Cachix hygiene.

## Check

Read-only:

```console
df -h /nix
nix path-info -Sh /run/current-system
nix-env --list-generations --profile /nix/var/nix/profiles/system
```

## Respond

1. Prefer the repository's automatic garbage collection and `scripts/cachix-hygiene.sh`. That script was fixed to prevent an accidental `nix store gc`, so do not bypass it with a manual store-wide collection.
2. If space is urgent, delete old system generations first, keeping the current one and at least one previous known-good generation: `sudo nix-env --delete-generations +3 --profile /nix/var/nix/profiles/system`. This changes what you can roll back to.
3. Then run `sudo nix-collect-garbage`.
4. On desktops, deploy only when you can sit at the machine.

Do not collect garbage during a deployment or while a build is running.

## Verify

`df -h /nix` shows recovered space, the host still boots its current generation, and a previous generation remains available for rollback.

## Related

- [Storage capacity](storage-capacity.md)
- [Deployment](../DEPLOYMENT.md)
