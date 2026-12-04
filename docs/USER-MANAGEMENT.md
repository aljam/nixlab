# User management

Users are declarative. `users.mutableUsers = false` is set in `modules/features/ssh.nix`, so accounts, groups and passwords exist only as the flake defines them. Changes made with `useradd`, `passwd` or `usermod` on a host are discarded on the next activation.

## Contents

- [Accounts](#accounts)
- [Add a user](#add-a-user)
- [SSH access](#ssh-access)
- [SSH key hygiene](#ssh-key-hygiene)
- [Passwords](#passwords)
- [Remove a user](#remove-a-user)
- [Observations](#observations)

## Accounts

| Account | Defined in | Hosts | Groups | Password | SSH keys |
|---|---|---|---|---|---|
| `aljam` | `users/aljam/nixos.nix`, `users/aljam/home.nix` | Every host (added by `mkHost` in `flake.nix`) | `wheel`, `media` | SOPS secret `aljam_password` from `secrets/common.yaml`, `neededForUsers = true`, owner `aljam`, mode `0400` | One key, comment `aljam@navi` |
| `pervitiner` | `users/pervitiner/nixos.nix`, `users/pervitiner/home.nix` | `r730` only (imported by `hosts/r730/configuration.nix`) | `wheel` | None declared ([KG-33](KNOWN-GAPS.md#kg-33-pervitiner-has-wheel-but-no-password)) | One ECDSA key |
| `deploy` | `modules/features/deploy-user.nix` | Every host (enabled in `flake.nix`). Only `r820`, `r730` and `r730xd` are deploy targets | `deploy` group | None | CI key with a forced command ([Security](SECURITY.md#deployment-access)) |
| `restic-backup` | `modules/features/restic-backup.nix` | Hosts with Restic jobs | none | System user, no login | none |

Home Manager configuration for a user is wired in `flake.nix` (`home-manager.users.aljam`) or in the host file (`home-manager.users.pervitiner` in `hosts/r730/configuration.nix`).

## Add a user

1. Create `users/<name>/nixos.nix` with `users.users.<name>`.
2. Import it from the host that needs it, as `hosts/r730/configuration.nix` does for `pervitiner`. Use `flake.nix` only for an account that belongs on every host.
3. Add a password hash as a SOPS secret and reference it through `hashedPasswordFile` ([Add a secret](SECRETS.md#add-a-secret)). The target SOPS file must already list the host as a recipient ([Who can decrypt what](SECRETS.md#who-can-decrypt-what)).
4. Add the user to `wheel` only if they need administrative access. Membership in `wheel` also grants SSH login (see below).
5. Give every key a `user@device` comment.
6. Run the checks in [Required validation](CONTRIBUTING.md#required-validation), including `python3 scripts/check-ssh-key-comments.py`.

A pattern drawn from `users/aljam/nixos.nix`:

```nix
{ config, pkgs, ... }:
{
  users.users.example = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAA... example@laptop"
    ];
    hashedPasswordFile = config.sops.secrets.example_password.path;
  };

  sops.secrets.example_password = {
    sopsFile = ../../secrets/common.yaml;
    neededForUsers = true;
  };
}
```

The secret declaration above is a pattern, not a working entry. `neededForUsers` secrets are consumed during user creation, not by a service, so the repository's secret-usage check treats them as exempt from a restart consumer ([Enforcement](SECRETS.md#enforcement)).

## SSH access

`modules/features/ssh.nix` is imported by every host through `modules/roles/common.nix`.

| Setting | Value |
|---|---|
| `AllowGroups` | `wheel`, plus `deploy` when `roles.security.deployUser.enable` is true |
| `AllowUsers` | Not set. The earlier statement that `aljam` is allowed by a separate `AllowUsers` rule was wrong. `aljam` is allowed because it is in `wheel` |
| Authentication | Public key only. `PasswordAuthentication`, `KbdInteractiveAuthentication`, `PermitEmptyPasswords` and `PermitRootLogin` are off, and assertions fail the build if they are changed |
| Forwarding | X11, TCP and agent forwarding are disabled |
| Limits | `MaxAuthTries = 3`, `LoginGraceTime = 20`, fail2ban jail `sshd` (5 retries in 10 minutes, one-hour ban) |
| Algorithms | Curve25519 and hybrid post-quantum key exchange, AEAD ciphers, encrypt-then-MAC SHA-2 MACs |

Consequences:

- Adding a user to `wheel` grants SSH access and sudo together. There is no way to grant one without the other with the current module.
- A non-administrative automation account would need an additional group in `AllowGroups`. The repository has none ([Security](SECURITY.md#deployment-access) for the `deploy` pattern).
- Because direct root login is off, remote activation uses the `deploy` user or a wheel user ([Deployment](DEPLOYMENT.md#two-delivery-paths)).
- SSH is reachable from any source address on the LAN; there is no source restriction ([KG-22](KNOWN-GAPS.md#kg-22-ssh-reachable-from-any-source)).

## SSH key hygiene

Every authorized key needs a `user@device` comment so the inventory is readable and rotation is safe. `scripts/check-ssh-key-comments.py` enforces it in the `security.yml` workflow ([Testing and CI](TESTING-AND-CI.md#github-workflows)). The script only inspects quoted strings that begin with `ssh-`. It does not see `ecdsa-sha2-*` or `sk-*` keys ([KG-33](KNOWN-GAPS.md#kg-33-pervitiner-has-wheel-but-no-password)).

```text
ssh-ed25519 AAAA... aljam@navi
```

| User | Key comment | Status |
|---|---|---|
| `aljam` | `aljam@navi` | One key is declared for the account on every host. Whether it is also used from other devices cannot be determined from the repository. Separate per-device keys are preferable |
| `pervitiner` | Does not name the account | Owner to confirm, see [KG-33](KNOWN-GAPS.md#kg-33-pervitiner-has-wheel-but-no-password) |

### Rotate a key

1. Generate a new key on the device.
2. Add its public key with a `user@device` comment, keeping the old key.
3. Deploy the affected hosts ([Deployment](DEPLOYMENT.md#deploy)).
4. Confirm the new key authenticates in a second session before closing the first.
5. Remove the old key and deploy again.
6. Update the table above.

Do not reuse a key across devices. Remove a lost device's key immediately. Public keys are not secret, but the corresponding private key is. Never commit a private key.

## Passwords

Passwords exist for `sudo` and console login, not for SSH. They are stored as hashes in SOPS and read through `hashedPasswordFile`. Generate a hash on a trusted machine without echoing the password:

```bash
mkpasswd -m yescrypt
```

Store only the hash in SOPS. `mkpasswd` is provided by the `mkpasswd` package (`nix shell nixpkgs#mkpasswd`); it is not part of the repository's tooling. Rotation follows [Rotate a secret](SECRETS.md#rotate-a-secret). Keep the hash out of shell history and logs.

`security.sudo.wheelNeedsPassword` must stay true; an assertion in `modules/features/security-policy.nix` enforces it. An account in `wheel` without a password therefore cannot use sudo, which is why `pervitiner` is flagged.

## Remove a user

1. Delete the account block and its home-manager entry.
2. Delete or reassign any secret that only that user needed ([Secrets](SECRETS.md)).
3. Deploy. With `mutableUsers = false` the account disappears at activation. Home directories are not deleted automatically.
4. If the account had keys on any other system, remove them there too. If a key may have been exposed, treat it as compromised ([Suspected exposure](SECRETS.md#suspected-exposure)).

## Observations

| Observation | Reference |
|---|---|
| `pervitiner` is in `wheel` with no password and an unchecked key | [KG-33](KNOWN-GAPS.md#kg-33-pervitiner-has-wheel-but-no-password) |
| SSH has no source restriction | [KG-22](KNOWN-GAPS.md#kg-22-ssh-reachable-from-any-source) |
| A single `aljam@navi` key is declared for all hosts | This page |
| The `deploy` account is the only path for CI-driven change; its key compromise is a fleet-wide risk | [KG-26](KNOWN-GAPS.md#kg-26-github-compromise-equals-fleet-root) |
