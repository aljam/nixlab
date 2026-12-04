# Contributing

How to change nixlab safely. Hosts pull `main` every night, so a merged change is a deployed change ([Updates](UPDATES.md#principle)). Keep changes small, reversible and reviewable.

`AGENTS.md` at the repository root holds the rules for automated agents. Humans are held to the same ones, summarised below.

## Contents

- [Principles](#principles)
- [Before you start](#before-you-start)
- [Required validation](#required-validation)
- [Commits and pull requests](#commits-and-pull-requests)
- [Code conventions](#code-conventions)
- [Documentation conventions](#documentation-conventions)
- [What never to commit](#what-never-to-commit)
- [Review checklist](#review-checklist)
- [Merging and after](#merging-and-after)

## Principles

`AGENTS.md` sets the review order:

1. Security: no secrets in the Nix store or argv, least-privilege systemd units, no world-readable secret paths, explicit listen addresses and CORS.
2. KISS: the smallest change that works. No new abstraction for a single use.
3. DRY: extract a shared module when three or more hosts repeat the same block.

Also from `AGENTS.md`:

- One concern per branch and pull request. Do not change more than one host's behaviour in a single pull request.
- Do not enable new services, open firewall ports or change secrets without explicit approval.
- Do not modify generated files, lock files or `.sops.yaml` unless that is the stated purpose of the change.
- Do not run deploy commands or `nixos-rebuild switch` unless you are the operator performing a deployment. Use `nixos-rebuild test` or `dry-activate` for trials.
- `AGENTS.md` forbids automated agents from reading, displaying, modifying, copying or committing `/run/secrets/**`, `*.age`, `secrets/**` and `.sops.yaml`. If a task seems to need one of them, stop and ask. Humans change these files only through the [SOPS workflow](SECRETS.md#add-a-secret).

## Before you start

1. Read the module and host configuration you will change ([Flake architecture](FLAKE.md), [Modules](MODULES.md), the page in [`hosts/`](HOSTS.md#roles)).
2. Check [Known gaps](KNOWN-GAPS.md) and [Pending changes](PENDING-CHANGES.md): another open pull request may touch the same file.
3. Branch from an up-to-date `main`.

```bash
git fetch origin
git switch -c <type>/<short-description> origin/main
```

## Required validation

Run these before opening a pull request. The first three are required by `AGENTS.md`.

```bash
# 1. Format. Rewrites files in place. CI runs the same formatter but only advisorily.
nix fmt

# 2. Evaluate the flake and every host without building
nix flake check --no-build --show-trace

# 3. Build every host the change can affect. Pull-request CI evaluates but does not build hosts.
nix build -L .#nixosConfigurations.<host>.config.system.build.toplevel

# 4. Full parity with the security workflow. Builds all checks including the VM tests; slow.
nix flake check --show-trace
```

Which hosts are affected: a change to `modules/roles/server-core.nix` affects `r820`, `r730` and `r730xd`; `modules/roles/desktop-node.nix` affects `navi` and `oryx`; `modules/roles/common.nix`, `users/` and anything in `commonModules` affect all five ([Hosts](HOSTS.md#shared-stack-on-every-server), [Flake architecture](FLAKE.md)). Build one affected server and one desktop at least; build all five for a change to common code.

Additional validation by change type:

| Change | Also run |
|---|---|
| Secrets, SOPS wiring, recipients | `bash scripts/sops-recovery-drill.sh --all` and `nix build -L .#checks.x86_64-linux.sops-recovery`. Update `.sops.yaml`, `sopsApprovedFiles` in `modules/features/sops.nix` and `scripts/sops_policy.py` together ([Secrets](SECRETS.md#add-a-secret)) |
| Firewall, ports, public services | `nix build -L .#checks.x86_64-linux.nftables-input-rules .#checks.x86_64-linux.service-exposure .#checks.x86_64-linux.public-service-hardening`; update [Networking](NETWORKING.md) |
| Monitoring, alerts, dashboards | `nix build -L .#checks.x86_64-linux.monitoring-coverage .#checks.x86_64-linux.alert-routing`; update [Monitoring](MONITORING.md) |
| Deploy tooling | `nix build -L .#checks.x86_64-linux.deploy-guard .#checks.x86_64-linux.deploy-behavior` |
| Workflows | `python3 scripts/check-action-pins.py`; actions must be pinned to full commit SHAs |
| Public endpoints | Edit `docs/public-endpoints.json`, then `nix build -L .#checks.x86_64-linux.public-endpoint-inventory`. `scripts/check-public-endpoints.sh` needs `curl` and `jq` and contacts the real endpoints |
| A new module or option | Add or extend a check ([Add a test](TESTING-AND-CI.md#add-a-test)) |
| Documentation only | The link check below |

State in the pull request which commands you ran and on which hosts you built. If you could not run something, say so. CI does not prove a deployment will work ([Coverage limits](TESTING-AND-CI.md#coverage-limits)).

## Commits and pull requests

Recent history on `main` uses short, imperative subjects, mostly Conventional Commits style with the pull-request number appended by the merge: `feat(desktop): ...`, `fix(radio): ...`, `security(ci): ...`, `docs(review): ...`, `chore: ...`. Some older commits are plain sentences. The repository has no commit hook, pull-request template or `CODEOWNERS` file, so none of this is enforced.

Recommended:

- Subject up to about 72 characters, `type(scope): imperative summary`. Types seen: `feat`, `fix`, `chore`, `docs`, `security`.
- Body explains why, not what. Reference the related pull request or issue.
- One logical change per commit. Do not mix formatting with behaviour.
- Pull-request description: what changed, why, which hosts are affected, how it was validated, what could break, how to roll back, and any owner action needed (new secret, GitHub setting, manual deploy).
- Open as draft first. Mark ready when validation has passed.
- Never force-push a branch other people reviewed without saying so.

Rollback for any change is to revert the merge commit and let the hosts pick it up, or to deploy the reverted revision ([Deployment](DEPLOYMENT.md#roll-back)).

## Code conventions

From `AGENTS.md` and the existing code:

- Prefer module options over inline configuration. Put reusable behaviour in `modules/features/` and keep `hosts/<name>/configuration.nix` thin.
- Gate features behind an `enable` option and wire them through a role or host, not by importing and hoping. Many modules in `modules/` are imported by roles and enabled per host ([Enablement patterns](MODULES.md#enablement-patterns)).
- Create secrets only through `mkSecret` with an explicit owner and group, mode `0400`, and the narrowest `restartUnits` that names a real unit ([Shared arguments](MODULES.md#shared-arguments-and-helpers)).
- Bind services to a specific address and open firewall ports with a source restriction, following the existing nftables input-rule patterns, not globally ([Networking](NETWORKING.md#firewall)).
- Harden new systemd units: dedicated user, `NoNewPrivileges`, `ProtectSystem`, `ProtectHome`, narrow `ReadWritePaths`. Use the repository's hardening helper where one exists ([Security](SECURITY.md#systemd-hardening)).
- Avoid hard-coded IP addresses; use `networking.fleet.<host>.ip` ([KG-12](KNOWN-GAPS.md#kg-12-hard-coded-addresses-in-modules)).
- Pin container images by digest or version, not `:latest` ([KG-25](KNOWN-GAPS.md#kg-25-mutable-container-image-tags)).
- Keep the formatter happy: `nix fmt` uses `nixfmt-tree`. Preserve existing structure instead of reorganising unrelated code.
- Do not hide failures: prefer an assertion with a message over a silent default.

## Documentation conventions

- One authoritative page per concept. Link instead of repeating. Check the [index](README.md) before adding a page.
- Describe what the repository does, with exact paths, option names and commands. Do not invent hostnames, ports, commands or options. If unsure, write "open question" and say what would resolve it.
- Separate facts from recommendations. Put observations in an "Observations" section or in [Known gaps](KNOWN-GAPS.md), not in prose that sounds like fact.
- Do not write private IP addresses, WWNs, ZFS host IDs, tokens, key material or decrypted values. Refer to `networking.fleet.<host>.ip` and to secret names. Public domain names and public Cachix cache names are fine.
- Label destructive commands before the code block and say what they change.
- Use fenced code blocks with a language tag (`bash`, `nix`, `yaml`, `mermaid`). Prefer tables for inventories, ports, secrets and troubleshooting.
- When a pending pull request changes documented behaviour, add a `Pending PR #NNN` note, not a rewrite of the baseline, and list it in [Pending changes](PENDING-CHANGES.md).
- Link check. There is no link checker in the repository. This local one-off verifies relative links and heading anchors, written for GitHub's slug rules:

```bash
python3 - <<'PY'
import re, pathlib, sys
def slug(h):
    h = re.sub(r'<[^>]+>', '', h.strip().lower()).replace('`', '')
    return re.sub(r'[^\w\- ]', '', h).replace(' ', '-')
def anchors(p):
    out, fence = set(), False
    for l in p.read_text().split('\n'):
        if l.lstrip().startswith('```'): fence = not fence; continue
        m = None if fence else re.match(r'^#{1,6}\s+(.*?)\s*$', l)
        if m: out.add(slug(re.sub(r'\[([^\]]*)\]\([^)]*\)', r'\1', m.group(1))))
    return out
bad = 0
for f in pathlib.Path('.').rglob('*.md'):
    if '.git' in f.parts: continue
    for i, l in enumerate(f.read_text().split('\n'), 1):
        for t in re.findall(r'(?<!!)\[[^\]]*\]\(([^)\s]+)\)', l):
            if t.startswith(('http', 'mailto:')): continue
            path, _, frag = t.partition('#')
            tgt = (f.parent / path) if path else f
            if not tgt.exists(): print(f'{f}:{i}: missing {t}'); bad += 1
            elif frag and tgt.suffix == '.md' and frag not in anchors(tgt): print(f'{f}:{i}: anchor {t}'); bad += 1
sys.exit(1 if bad else 0)
PY
```

Run it from the repository root. It needs only Python 3 and reads only Markdown files. Links inside code spans or fenced blocks that look like links produce false positives.

## What never to commit

| Never | Why | Do instead |
|---|---|---|
| Plaintext secrets, tokens, passwords, API keys, private keys, WireGuard or age keys | Git history is permanent and `main` is deployed to every host | Add a SOPS secret ([Secrets](SECRETS.md#add-a-secret)) |
| Decrypted SOPS output, or `/run/secrets/*` content, in logs, issues or PR text | Same | Quote the secret name only |
| `.env` files, key files, `*.age` | Gitleaks scans history, but a leak is still a leak | Keep them outside the checkout |
| Private IP addresses, WWNs, ZFS host IDs in documentation | They aid an attacker with a foothold | Use `networking.fleet.<host>.ip` |
| Changes to `.sops.yaml` recipients without review | Adding a recipient gives decrypt access | One PR, reviewed by the owner |
| Secrets in a Nix expression | Anything evaluated lands in the world-readable Nix store | `sops.secrets` with a file path |
| Broad firewall openings, `0.0.0.0` listeners, disabled authentication | Larger attack surface | Restrict by source address ([Networking](NETWORKING.md#risk-register)) |

If a secret was committed, follow [Suspected exposure](SECRETS.md#suspected-exposure) immediately. Rewriting history does not undo the exposure.

## Review checklist

- [ ] One concern, one host's behaviour at most, small diff.
- [ ] `nix fmt`, `nix flake check --no-build` and the affected host builds pass.
- [ ] No new secret material, no new world-readable path, no new open port without a source restriction and a stated reason.
- [ ] Assertions and checks still make sense. Nothing removed to get a build through.
- [ ] Documentation updated in the same pull request, with `KNOWN-GAPS` entries added or closed.
- [ ] Rollback and owner actions are written in the description.
- [ ] Desktop changes: you can reach the machine locally if it breaks.

## Merging and after

Branch protection is not visible from the repository, so confirm in GitHub settings which checks are required ([KG-26](KNOWN-GAPS.md#kg-26-github-compromise-equals-fleet-root)). After merging, the next nightly upgrade applies the change. For anything risky, deploy one host first with `nix run .#deploy -- <host>` and verify before the night run ([Deployment](DEPLOYMENT.md#verify)). Watch `nixos-upgrade.service` the next morning ([Troubleshooting](TROUBLESHOOTING.md#nixos-activation-failures)).
