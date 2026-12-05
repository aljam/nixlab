# Getting started

This page takes you from a clean machine to building and testing any host in the flake. Everything here is read-only or local unless a section says otherwise. For what the repository is, read [Architecture](ARCHITECTURE.md) first.

- [Prerequisites](#prerequisites)
- [Clone and inspect](#clone-and-inspect)
- [Build and evaluate](#build-and-evaluate)
- [Run checks](#run-checks)
- [Run the repository policy scripts](#run-the-repository-policy-scripts)
- [Access you need for operations](#access-you-need-for-operations)
- [Known setup problems](#known-setup-problems)

## Prerequisites

| Requirement | Why | Evidence |
|---|---|---|
| Nix with `nix-command` and `flakes` enabled | Every command below is a flake command. | `flake.nix` |
| Platform `x86_64-linux` | The flake defines exactly one system. | `system = "x86_64-linux"` in `flake.nix` |
| `git` and network access to GitHub | Inputs are fetched from GitHub; `deploy` compares `HEAD` with `origin/main`. | `flake.nix` inputs, deploy preamble |
| KVM (`/dev/kvm`) | `runNixOSTest` VM checks need it for reasonable speed. `navi` explicitly passes `/dev/kvm` into the Nix sandbox. | `hosts/navi/configuration.nix` (`nix.settings.extra-sandbox-paths`) |
| Python 3 | The policy scripts under `scripts/` are Python. `check-sops-file-consistency.py` needs PyYAML, hash-locked in `requirements-security.txt`. | `scripts/`, `.github/workflows/security.yml` |
| `sops` and an authorized age identity | Only to read or edit `secrets/*.yaml`. Not needed to build or evaluate. | [Secrets](SECRETS.md) |

There is no `devShell` output. Provide tools ad hoc, for example `nix shell nixpkgs#sops nixpkgs#age nixpkgs#ssh-to-age` (a suggestion, not a repository command).

Nix substitutes build outputs from the caches declared in `modules/features/nix-cache.nix`. On a machine that is not one of the fleet hosts, those caches are not trusted automatically, so builds can be slow. See [Cachix](../CACHIX.md#use-the-cache-from-a-non-fleet-machine).

## Clone and inspect

```bash
git clone https://github.com/Aljam/nixlab.git
cd nixlab
nix flake show                       # hosts, packages, checks, apps, formatter
nix flake metadata                   # inputs and their locked revisions
```

List things programmatically:

```bash
nix eval .#nixosConfigurations --apply builtins.attrNames
nix eval .#checks.x86_64-linux --apply builtins.attrNames
nix eval .#apps.x86_64-linux --apply builtins.attrNames
```

Inspect one option of one host without building it:

```bash
nix eval .#nixosConfigurations.r730xd.config.networking.proxyBackendPorts
nix eval .#nixosConfigurations.r730xd.config.networking.firewall.extraInputRules
nix eval .#nixosConfigurations.navi.config.networking.firewall.allowedTCPPorts
```

Fleet addressing lives in `modules/features/networking-options.nix` (`networking.fleet.<host>.ip`). The docs deliberately do not copy addresses; read them with `nix eval .#nixosConfigurations.<host>.config.networking.fleet --json`.

## Build and evaluate

| Goal | Command | Cost |
|---|---|---|
| Format check | `nix fmt -- --ci` | seconds |
| Evaluate everything, build nothing | `nix flake check --no-build` | minutes; this is the gate `AGENTS.md` asks for |
| Build one host's system closure | `nix build .#nixosConfigurations.<host>.config.system.build.toplevel --no-link --print-out-paths` | minutes to hours depending on cache hits |
| Dry-run what would be built | `nix build .#nixosConfigurations.<host>.config.system.build.toplevel --dry-run` | evaluation only |

Replace `<host>` with `navi`, `oryx`, `r820`, `r730` or `r730xd`.

A `nix build` of a server on a desktop is fine because the build only produces store paths; nothing is activated. Never run `nixos-rebuild switch` or `nixos-rebuild test` against a host unless you intend to change it. Activation commands are covered in [Deployment](DEPLOYMENT.md).

## Run checks

`checks.x86_64-linux` holds 48 checks. Most are cheap evaluation checks; roughly half are NixOS VM tests (see [Testing and CI](TESTING-AND-CI.md) for the full list).

```bash
nix flake check --no-build --show-trace      # evaluate every check, build none
nix build .#checks.x86_64-linux.service-exposure          # one cheap eval check
nix build .#checks.x86_64-linux.nftables-input-rules      # firewall rule shape
nix build .#checks.x86_64-linux.monitoring-health --print-build-logs   # a VM test
nix build .#packages.x86_64-linux.firewall-isolation --print-build-logs   # VM test not in `checks`
nix build .#packages.x86_64-linux.admin-isolation --print-build-logs      # VM test not in `checks`
```

Use `nix build`, not `nix run`, for checks: they are derivations, not programs. The old instruction `nix run .#checks.x86_64-linux.<name>` in earlier docs did not work.

`nix flake check` without `--no-build` builds all 48 checks including the VM tests. The `Evaluate Nix checks` CI job and `nix run .#deploy` both do this. Budget accordingly.

## Run the repository policy scripts

CI runs these from the repository root. They read the repository only and never decrypt secrets.

```bash
python3 -m venv .venv && . .venv/bin/activate
python3 -m pip install --require-hashes -r requirements-security.txt

python3 scripts/check-action-pins.py             # workflow actions pinned to full SHAs
python3 scripts/check-ssh-key-comments.py        # authorized keys carry user@device comments
python3 scripts/check-sops-recipients.py         # .sops.yaml recipients match the policy
python3 scripts/check-sops-file-consistency.py   # secret files, rules and host policy agree
python3 scripts/check-sops-usage.py              # sops.secrets declarations match files
python3 scripts/check-sops-host-usage.py         # a host only declares secrets it may decrypt
python3 scripts/check-security-invariants.py     # runs `nix eval` against r730xd
bash scripts/sops-recovery-drill.sh --all        # non-decrypting recovery drill
```

`scripts/check-public-endpoints.sh` sends real HTTPS requests to the public hostnames in `docs/public-endpoints.json`. Run it only from a machine you are happy to see in your edge logs.

> **Warning: do not run `scripts/cachix-hygiene.sh` locally.** On `main` it executes `nix store gc` because of unescaped backticks in two `echo` strings. See [Known gaps](KNOWN-GAPS.md#kg-02-cachix-hygienesh-runs-nix-store-gc).

## Access you need for operations

| Task | Access |
|---|---|
| Read the repo, build, run checks | None beyond Nix and GitHub read access |
| Edit secrets | An age identity listed in `.sops.yaml` for that file. The operator recipient is an SSH-derived age key. See [Secrets](SECRETS.md) |
| Deploy to `r820`, `r730`, `r730xd` | The deploy SSH private key (`NIXLAB_DEPLOY_KEY` or `~/.ssh/nixlab_deploy`). It is restricted by a forced command. See [Deployment](DEPLOYMENT.md) |
| Administer a host | SSH key for a user in `wheel` (the `aljam` user; `pervitiner` on `r730`). Root SSH login is disabled |
| Push to Cachix | `CACHIX_AUTH_TOKEN`, held as a GitHub Actions secret |
| Change pfSense, HAProxy or DNS | Outside this repository. No configuration for them is stored here |

## Known setup problems

- `flake.lock` on `main` has no entry for the `pulsemeeter` input that `flake.nix` declares. Any evaluation that is allowed to write the lock file will modify it and leave your tree dirty; `deploy` refuses a dirty tree. Pass `--no-write-lock-file` to inspect safely. See [Known gaps](KNOWN-GAPS.md#kg-01-flakelock-is-missing-the-pulsemeeter-pin).
- Nix may print a "Git tree is dirty" warning for the same reason. Check `git status` before assuming you changed something.
