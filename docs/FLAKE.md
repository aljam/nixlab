# Flake

What `flake.nix` pulls in and provides, and how to add things to it.

- [Inputs](#inputs)
- [Outputs](#outputs)
- [Where configuration belongs](#where-configuration-belongs)
- [How to add things safely](#how-to-add-things-safely)

## Inputs

"Follows" means the input reuses this flake's own `nixpkgs`, which keeps the lock file and closures smaller.

| Input | Source | Follows | Used for |
|---|---|---|---|
| `nixpkgs` | `nixos/nixpkgs`, `nixos-unstable` | n/a | Every host |
| `nixpkgs-stable` | `nixos/nixpkgs`, `nixos-26.11` | n/a | Lutris and LibreOffice |
| `sops-nix` | `Mic92/sops-nix` | Yes | Secrets, every host |
| `home-manager` | `nix-community/home-manager` | Yes | User environment, every host |
| `disko` | `nix-community/disko` | Yes | Disks on `r730` and `r730xd` |
| `nixos-hardware` | `NixOS/nixos-hardware` | Yes | `oryx` |
| `lanzaboote` | `nix-community/lanzaboote`, `v1.2.0` | Yes | Secure Boot on desktops |
| `nix-cachyos-kernel` | `xddxdd/nix-cachyos-kernel` | Yes | Desktop kernel |
| `plasma-manager` | `nix-community/plasma-manager` | Yes | Plasma settings |
| `hyprland` | `hyprwm/Hyprland` | No, keeps its cache | Hyprland |
| `hyprland-virtual-desktops` | `levnikmyskin/hyprland-virtual-desktops` | Yes | Hyprland plugin |
| `naitre` | `silrypboltec/NaitreHUD`, `bleeding` | Yes | NaitreHUD session |
| `dms` | `duxlabs-dev/dux-shell` | No | Dank Material Shell |
| `dms-plugin-registry` | `duxlabs-dev/dux-plugin-registry` | Yes | Shell plugins |
| `nix-flatpak` | `gmodena/nix-flatpak` | No | Flatpak on desktops |
| `nur` | `nix-community/NUR` | Yes | Community packages on desktops |
| `artcraft` | `Hy4ri/artcraft-flake` | Yes | Desktop overlay |
| `pulsemeeter` | `theRealCarneiro/pulsemeeter` | Yes | Desktop audio mixer |
| `nix-alias-browser` | `rezadoz/nix-alias-browser` | Yes | Desktop tool |
| `opencode-desktop` | `anomalyco/opencode`, `v2.6.4` | Yes | OpenCode on desktops |
| `jonabron` | `silrypboltec/jonabron` | Yes | Desktop packages, and Urbit on `r730xd` |
| `llama-cpp` | `ggml-org/llama.cpp`, pinned commit | No, keeps its cache | Inference on `r730` |
| `nix-minecraft` | `Infinidoge/nix-minecraft` | Yes | NeoForge Minecraft server on `r730xd` |
| `urbit-mcp` | `gwbtc/urbit-mcp` | Not a flake | Urbit MCP |
| `maunium-stickerpicker-nix` | `h7x4/maunium-stickerpicker-nix` | Yes | Kept on purpose. Current Nix code does not reference this input |

Do not edit `flake.lock` by hand. See [Updates](UPDATES.md).

## Outputs

| Output | Contents |
|---|---|
| `nixosConfigurations` | `navi`, `oryx`, `r820`, `r730`, `r730xd` |
| `apps` | `deploy` and `deploy-plan`, from `scripts/apps.nix` |
| `checks` | 48 checks, from `tests/default.nix` ([Testing and CI](TESTING-AND-CI.md)) |
| `packages` | `installer-iso`, `urbit-mcp`, plus the VM tests `firewall-isolation` and `admin-isolation`, which `nix flake check` does not build |
| `devShells` | `math` and `sec` |
| `formatter` | `nixfmt-tree` |

The only supported system is `x86_64-linux`.

## Where configuration belongs

How the layers combine is in [Architecture](ARCHITECTURE.md#how-a-host-is-composed).

| It applies to | Put it in |
|---|---|
| Every host | `modules/roles/common.nix` |
| All servers, or all desktops | The matching file in `modules/roles/` |
| Any host that turns it on | `modules/features/<name>.nix` with an `enable` option |
| One machine | `hosts/<host>/configuration.nix` |
| Addresses and domains | `modules/features/networking-options.nix` |
| A person | `users/<name>/` |

## How to add things safely

All procedures below assume you are working on a branch and will open a PR. Run the validation in [Contributing](CONTRIBUTING.md#required-validation) before pushing. No step requires activating anything on a host.

### Add a module

1. Create `modules/features/<name>.nix`. Define options under `options.modules.features.<name>` with an `enable` option defaulting to `false`.
2. Wrap the config in `lib.mkIf cfg.enable`. Bind to `config.networking.servicesBindAddress` or loopback, never a wildcard.
3. Declare any secret through `mkSecret` (see below), not raw `sops.secrets`.
4. Import the file from the host or role that needs it, then enable it.
5. If the service listens on a port a proxy should reach, add it to `networking.proxyBackendPorts`. If it must never be proxied, add it to `networking.internalOnlyPorts`.
6. Evaluate: `nix flake check --no-build`. The `service-exposure` and `public-service-hardening` checks will flag new exposure.

### Add a service to an existing host

1. Write the feature module as above.
2. In `hosts/<host>/configuration.nix`, import it and set `modules.features.<name>.enable = true`.
3. Open the port only for the source address that needs it. Use the existing `networking.firewall.extraInputRules` pattern with `ip saddr <source> tcp dport <port> accept` on a single line. A rule split across two lines breaks the nftables load; `tests/nftables-input-rules.nix` guards this.
4. If the service is public, update `docs/public-endpoints.json` and the HAProxy side (outside this repository). See [Networking](NETWORKING.md#public-services).
5. Add or extend monitoring: a scrape target, an alert rule in `modules/features/prometheus/rules/`, and a runbook entry if it pages.

### Add a user

1. Create `users/<name>/nixos.nix` defining `users.users.<name>` with `isNormalUser`, groups, and `openssh.authorizedKeys.keys`. The key comment must follow `user@device`, enforced by `scripts/check-ssh-key-comments.py`.
2. Prefer `hashedPasswordFile` from a SOPS secret with `neededForUsers = true`. Without a password, sudo cannot authenticate because `security-policy.nix` asserts that sudo needs a password.
3. Import the file from the one host that needs it. Accounts are immutable at runtime (`users.mutableUsers = false`), so every change must go through the flake.
4. SSH access is limited to `AllowGroups wheel` plus the `deploy` group. A new user must be in `wheel` to log in. See [User management](USER-MANAGEMENT.md).

### Add a host

The authoritative procedure, including every file that holds a host list, is in [Host onboarding](HOST-ONBOARDING.md#repository-changes). In short: a host directory, a `networking.fleet` entry, its name in the `nixosConfigurations` list in `flake.nix`, and SOPS recipients in three places. Non-security CI reads host names from the flake.

### Add a secret

1. Pick the narrowest existing `secrets/<file>.yaml` whose recipients already match the hosts that need the secret. Do not widen a file's recipients just to reuse it. Create a new file only when the recipient set differs, and add an explicit rule to `.sops.yaml` (broad fallback rules are forbidden by CI).
2. Edit with `sops secrets/<file>.yaml` as a recipient, and add the key. Never paste the value into a command line, PR or chat.
3. Declare it in the consuming module using `mkSecret` (mode `0400`, explicit `owner`/`group`, `restartUnits` when a service must reload on rotation).
4. If the secret must be owned by root, add it to the allowlist in `modules/features/sops.nix` and `scripts/sops_policy.py`, and document why in [`docs/security/sops-root-owned-secrets.md`](security/sops-root-owned-secrets.md).
5. Run the policy scripts listed in [Getting started](GETTING-STARTED.md#run-the-repository-policy-scripts).
