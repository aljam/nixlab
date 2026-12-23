# Flake reference

This page documents `flake.nix`: its inputs, outputs and composition rules. It also gives step-by-step procedures for adding a host, module, user, service or secret. The layout overview is in [Architecture](ARCHITECTURE.md).

- [Inspect the flake](#inspect-the-flake)
- [Inputs](#inputs)
- [Outputs](#outputs)
- [Module composition](#module-composition)
- [Shared versus host-specific configuration](#shared-versus-host-specific-configuration)
- [How to add things safely](#how-to-add-things-safely)
- [Observations](#observations)

## Inspect the flake

```bash
nix flake show                                   # all outputs
nix flake show --json | jq 'keys'                # machine-readable (jq is not provided by the repo)
nix flake metadata                               # locked input revisions
nix eval .#nixosConfigurations --apply builtins.attrNames
nix eval .#checks.x86_64-linux --apply builtins.attrNames
```

The flake supports only `x86_64-linux`. Outputs are keyed by that single system.

## Inputs

The table is generated from `flake.nix` at `main` (commit `abb49ec`). "Follows" means `inputs.<x>.follows` is set, which shares one `nixpkgs` or `home-manager` instance.

| Input | Source | Follows | Used by |
|---|---|---|---|
| `nixpkgs` | `github:nixos/nixpkgs/nixos-unstable` | n/a | Every host. Also supplies `pkgs.nixfmt-tree` and `pkgs.testers` |
| `nixpkgs-stable` | `github:nixos/nixpkgs/nixos-26.11` | n/a | Only `stablePackages.lutris` (desktops, `users/aljam/modules/desktop/apps.nix`) |
| `nix-cachyos-kernel` | `github:xddxdd/nix-cachyos-kernel/release` | `nixpkgs` | Overlay for the CachyOS kernel used by `desktop-node.nix` |
| `nixos-hardware` | `github:NixOS/nixos-hardware/master` | `nixpkgs` | `nixosModules.system76` for `oryx` only |
| `artcraft` | `github:Hy4ri/artcraft-flake` | `nixpkgs` | Overlay on desktops |
| `sops-nix` | `github:Mic92/sops-nix` | `nixpkgs` | `sops-nix.nixosModules.sops` on every host |
| `home-manager` | `github:nix-community/home-manager` | `nixpkgs` | `home-manager.nixosModules.home-manager` on every host |
| `plasma-manager` | `github:nix-community/plasma-manager/trunk` | `home-manager` | Desktops (`homeModules.plasma-manager`) |
| `disko` | `github:nix-community/disko` | `nixpkgs` | `r730`, `r730xd` |
| `nix-flatpak` | `github:gmodena/nix-flatpak` | none | Desktops |
| `hyprland` | `github:hyprwm/Hyprland` | none | `modules/features/hyprland.nix` |
| `hyprland-virtual-desktops` | `github:levnikmyskin/hyprland-virtual-desktops` | `nixpkgs` | Desktops |
| `nur` | `github:nix-community/NUR` | `nixpkgs` | Desktops (`nur.modules.nixos.default`; `inputs.nur` in `users/aljam/modules/desktop/apps.nix`) |
| `opencode-desktop` | `github:tomsch/opencode-desktop-nix` | `nixpkgs` | `users/aljam/modules/core/opencode.nix` |
| `llama-cpp` | `github:ggml-org/llama.cpp/b12611` | none | `modules/features/inkling-inference.nix` (`r730`, disabled). Pinned to a release tag |
| `nix-minecraft` | `github:Infinidoge/nix-minecraft` | `nixpkgs` | `modules/features/minecraft-fabric.nix` (`r730xd`) |
| `maunium-stickerpicker-nix` | `github:h7x4/maunium-stickerpicker-nix` | `nixpkgs` | No Nix file references it. See [Observations](#observations) |
| `pulsemeeter` | `github:theRealCarneiro/pulsemeeter` | `nixpkgs` | `users/aljam/modules/desktop/pulsemeeter.nix` (desktops) |
| `nix-alias-browser` | `github:rezadoz/nix-alias-browser` | `nixpkgs` | `modules/features/nix-alias-browser.nix` |
| `jonabron` | `github:silrypboltec/jonabron` | `nixpkgs` | Desktops |
| `urbit-mcp` | `github:gwbtc/urbit-mcp` | n/a (`flake = false`) | `modules/features/urbit-mcp.nix` |
| `lanzaboote` | `github:nix-community/lanzaboote/v1.2.0` | `nixpkgs` | `modules/features/secure-boot.nix` (desktops import it; `navi` and `oryx` enable it). Pinned to a release tag |

Facts about the lock:

- `flake.lock` has 55 nodes: `nixpkgs`, `nixpkgs-stable`, two extra `nixpkgs_N` copies and two `nixpkgs-lib` copies.
- Every input declared in `flake.nix` is locked ([KG-01](KNOWN-GAPS.md#kg-01-flakelock-is-missing-the-pulsemeeter-pin), resolved).
- Lock updates are normally automated by `updates.yml` (see [Updates](UPDATES.md)). Do not edit `flake.lock` by hand.

## Outputs

| Output | Contents | Notes |
|---|---|---|
| `nixosConfigurations.{navi,oryx,r820,r730,r730xd}` | One `lib.nixosSystem` per host built by `mkHost` | The only way hosts are defined |
| `formatter.x86_64-linux` | `pkgs.nixfmt-tree` | `nix fmt` formats; `nix fmt -- --ci` verifies |
| `packages.x86_64-linux.firewall-isolation` | `runNixOSTest ./tests/firewall.nix` | VM test; not in `checks`, so `nix flake check` does not build it. `vm-tests.yml` does |
| `packages.x86_64-linux.admin-isolation` | `tests/runtime-isolation.nix` with `test = "admin-isolation"` | Same as above |
| `packages.x86_64-linux.installer-iso` | `modules/installer` on `nixos-minimal` | Recovery installer image. Not a host: it is not in `nixosConfigurations`, so deploy, the host CI matrix and the per-host SOPS checks never see it. [Recovery](RECOVERY.md) |
| `apps.x86_64-linux.deploy` | Guarded deploy over SSH | [Deployment](DEPLOYMENT.md) |
| `apps.x86_64-linux.deploy-plan` | Same guards, prints targets, never connects | [Deployment](DEPLOYMENT.md) |
| `checks.x86_64-linux.*` | 49 checks | [Testing and CI](TESTING-AND-CI.md) |

Not present: `overlays`, `nixosModules`, `devShells`, `templates`, `legacyPackages`. Overlays from inputs (`nix-cachyos-kernel`, `artcraft`) are applied inside `desktopModules`, not exported.

## Module composition

`mkHost { hostname, extraModules }` builds every host from the same recipe. `specialArgs` contains `inputs`, `stablePackages` and `hostname`; Home Manager receives the same set through `extraSpecialArgs`.

```text
commonModules { hostname }
  modules/features/nix-gc                    scheduled GC, retention options
  modules/roles/common.nix                   imports the always-on features (see below)
  modules/features/deploy-user.nix
  sops-nix, home-manager
  inline: roles.security.deployUser.enable = true
  inline: nix-gc enable, Sun 03:00, keep 4 generations / 14 days
+ hosts/<hostname>/configuration.nix
+ users/aljam/nixos.nix
+ system.configurationRevision = self.rev or self.dirtyRev or ""
+ extraModules
    navi:   desktopModules
    oryx:   desktopModules + nixos-hardware.nixosModules.system76
    r820:   none
    r730:   disko
    r730xd: disko
```

`modules/roles/common.nix` imports `boot`, `log-agent`, `networking-options`, `nix-cache`, `sops`, `ssh`, `security-policy`, `systemd-hardening`, `audit-logging` and `automatic-updates`. It also sets the time zone (`America/Toronto`) and a default `system.stateVersion`.

`desktopModules` (navi and oryx) add Plasma Manager, AppImage with binfmt, the two overlays, `nix-flatpak` and `nur`. They also raise nix-gc retention to 8 generations and 30 days with `lib.mkForce`. Desktop-only features such as Hyprland, OpenDeck, Baloo portal compatibility, and nix-alias-browser live in `modules/roles/desktop-node.nix`.

`deployHosts = [ "r820" "r730" "r730xd" ]` feeds only the deploy apps. The `deploy` user exists on all five hosts because `deploy-user.nix` is in `commonModules`.

`system.configurationRevision` embeds the Git revision. The `drift-monitoring` module and the deployment freshness alerts rely on it.

## Shared versus host-specific configuration

| Concern | Where it belongs | Example |
|---|---|---|
| Applies to every host | `modules/roles/common.nix` or `commonModules` | SSH policy, SOPS, systemd hardening baseline, auto-upgrade |
| Applies to a class of hosts | `modules/roles/*.nix` | `server-core.nix` for static IP and nftables; `desktop-node.nix` for Hyprland, Tailscale |
| A reusable service | `modules/features/<name>.nix` with `modules.features.<name>.enable` | `vaultwarden`, `loki` |
| Facts about this specific machine | `hosts/<host>/configuration.nix` and its hardware files | `hostId`, disk layout, which features to enable, per-host `allowedClients` |
| Fleet-wide facts (addresses, domains) | `modules/features/networking-options.nix` | `networking.fleet.<host>.ip` |
| Account definitions | `users/<name>/` | `users/aljam/nixos.nix` |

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

The authoritative procedure, including every file that holds a host list, is in [Host onboarding](HOST-ONBOARDING.md#repository-changes). In short: a host directory, a `networking.fleet` entry, a `hostConfigurations` entry in `flake.nix`, SOPS recipients in three places, and the CI host lists.

### Add a secret

1. Pick the narrowest existing `secrets/<file>.yaml` whose recipients already match the hosts that need the secret. Do not widen a file's recipients just to reuse it. Create a new file only when the recipient set differs, and add an explicit rule to `.sops.yaml` (broad fallback rules are forbidden by CI).
2. Edit with `sops secrets/<file>.yaml` as a recipient, and add the key. Never paste the value into a command line, PR or chat.
3. Declare it in the consuming module using `mkSecret` (mode `0400`, explicit `owner`/`group`, `restartUnits` when a service must reload on rotation).
4. If the secret must be owned by root, add it to the allowlist in `modules/features/sops.nix` and `scripts/sops_policy.py`, and document why in [`docs/security/sops-root-owned-secrets.md`](security/sops-root-owned-secrets.md).
5. Run the policy scripts listed in [Getting started](GETTING-STARTED.md#run-the-repository-policy-scripts).

## Observations

These are facts for the reader, not changes made by this documentation.

- `maunium-stickerpicker-nix` is declared and locked, but no `.nix` file references `inputs.maunium-stickerpicker-nix`. It adds a lock node and fetch cost. The sticker workflow uses `scripts/upload-stickers.py` and `scripts/index-to-msc2545.py`.
- `nixpkgs-stable` is used for one package (`lutris`). The cost is an extra evaluation of a second `nixpkgs` for every host build.
- `deploy` and `deploy-plan` accept any host name as an argument and do not check it against `deployHosts`. The forced command on the receiving side still limits what the key can do.
- `deploy-plan` runs a full `nix flake check --show-trace` before printing the plan. It is read-only with respect to hosts but not cheap.
- Documentation drift fixed in this rewrite: the previous page told readers to use `nix run .#checks.<name>`. Checks are derivations; use `nix build .#checks.x86_64-linux.<name>`.
