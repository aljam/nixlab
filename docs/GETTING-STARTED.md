# Getting started

From a fresh clone to building and testing any host. Nothing on this page changes a running system.

## Prerequisites

- An `x86_64-linux` machine with Nix, and `nix-command` and `flakes` enabled.
- `/dev/kvm` if you want to run the VM tests at a reasonable speed.
- `sops` and an authorised age key, only if you need to edit secrets ([Secrets](SECRETS.md)).

Machines outside the fleet do not trust its binary caches, so first builds can be slow. See [Cachix](../CACHIX.md#use-the-cache-from-a-non-fleet-machine).

## Clone and inspect

```bash
git clone https://github.com/Aljam/nixlab.git && cd nixlab
nix flake show        # hosts, checks, apps, shells
nix flake metadata    # inputs and locked revisions
```

Read any option without building:

```bash
nix eval .#nixosConfigurations.r730xd.config.networking.proxyBackendPorts
```

## Build and test

| Goal | Command | Cost |
|---|---|---|
| Check formatting | `nix fmt -- --ci` | Seconds |
| Evaluate everything | `nix flake check --no-build` | Minutes |
| Build one host | `nix build .#nixosConfigurations.<host>.config.system.build.toplevel --no-link` | Minutes to hours, depending on the cache |
| Run one check | `nix build .#checks.x86_64-linux.service-exposure --print-build-logs` | Varies |
| Run every check | `nix flake check` | Slow; includes the VM tests |

Building a server on a desktop is safe, because nothing is activated. Checks are builds, not programs, so use `nix build`, not `nix run`. The full list is in [Testing and CI](TESTING-AND-CI.md).

There are two optional shells: `nix develop .#math` (Python with NumPy, SciPy, pandas and Jupyter) and `nix develop .#sec` (GDB, Rizin and pwntools).

## Run the repository policy scripts

CI runs these from the repository root. They never decrypt secrets.

```bash
python3 -m venv .venv && . .venv/bin/activate
python3 -m pip install --require-hashes -r requirements-security.txt

python3 scripts/check-action-pins.py             # workflow actions are pinned
python3 scripts/check-ssh-key-comments.py        # SSH keys name their owner and device
python3 scripts/check-sops-recipients.py         # recipients match the policy
python3 scripts/check-sops-file-consistency.py   # files, rules and policy agree
python3 scripts/check-sops-usage.py              # declarations match files
python3 scripts/check-sops-host-usage.py         # hosts declare only what they can decrypt
python3 scripts/check-security-invariants.py     # evaluates r730xd
bash scripts/sops-recovery-drill.sh --all        # recovery drill, no decryption
```

`scripts/check-public-endpoints.sh` is different: it sends real requests to the public sites.

## Access for operations

| Task | You need |
|---|---|
| Build and test | Nothing beyond Nix |
| Edit a secret | An age key listed for that file |
| Deploy a server | The deploy key ([Deployment](DEPLOYMENT.md#prerequisites)) |
| Administer a host | An SSH key for a user in `wheel` |
| Change pfSense, HAProxy or DNS | Access to those systems; they are not in this repository |

Next: [Contributing](CONTRIBUTING.md) to make a change, or [Deployment](DEPLOYMENT.md) to activate one.
