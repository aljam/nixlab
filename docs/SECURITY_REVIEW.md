# Security review (KISS / DRY)

Complements `CODE_REVIEW.md`. Scope: flake.nix, .sops.yaml, .gitignore, modules/roles/common.nix, modules/features/{ssh,deploy-user,security-policy}.nix. Not yet reviewed: individual service modules, hosts/*, CI workflows, tests/.

## Strengths
- SSH is key-only, group-restricted, forwarding disabled, AEAD/modern KEX only, firewalled to LAN + Tailscale, with regression assertions.
- The deploy user is pull-based with a forced command, `restrict`, `from=`, a single sudo rule, and a check that the rev is the tip of `refs/heads/main`.
- SOPS rules give per-host least privilege; security-policy.nix asserts secret ownership and proxy port exposure.
- `users.mutableUsers = false`; sudo is asserted to require a password.

## Security findings
1. Medium: push access to `main` is root on r820, r730 and r730xd through deploy. Enable branch protection, required review and signed commits on main, and 2FA on the account.
2. Medium: small third-party inputs (jonabron, artcraft, nix-alias-browser, opencode-desktop, maunium-stickerpicker-nix, pulsemeeter, urbit-mcp) are trusted via flake.lock only. Review their lock bumps and keep them off servers.
3. Low: on desktops tailscaled accepts all traffic on tailscale0 (documented in ssh.nix). Tighten with Tailscale ACLs.
4. Low: nothing stops an unencrypted `secrets/*.yaml` being committed. Add a CI check that each file has a top-level `sops:` key.
5. Low: `.sops.yaml` mixes an ssh-ed25519 recipient (`&aljam`) with age keys. Confirm this is intended and keep an offline backup of the key.

## DRY findings
1. deploy-user.nix writes `[0-9a-f]` 40 times in the sudo rule. Replace with `lib.concatStrings (lib.replicate 40 "[0-9a-f]")`; the result is identical.
2. hyprland, nix-flatpak and llama-cpp do not follow nixpkgs. Document why (binary caches) or add follows.
3. Remove names destructured in `outputs` that are unused (check jonabron, llama-cpp).
4. `pkgs` (legacyPackages, no unfree) and `pkgs-stable` (allowUnfree) differ in policy. Pick one.

## KISS findings
- mkHost / commonModules / desktopModules are simple. Keep desktop-only inputs out of commonModules.
- Keep service assertions in the owning feature module, as security-policy.nix already prescribes.

## Suggested small PRs
1. Branch protection and signed commits (GitHub setting).
2. deploy-user.nix sudo pattern via `lib.replicate`.
3. CI check that secrets/*.yaml are sops-encrypted.
4. Audit unused or unfollowed flake inputs.
