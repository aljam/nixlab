# Security KISS/DRY review — 2026-12-15

Scope: `main` at `f85c050`. Static review of the flake, roles, security modules, SOPS policy, firewall rules, and tests. No hosts were built and no secrets were decrypted.

## Verdict

No high-severity issues were found in the reviewed scope. The baseline is strong: SSH is key-only with root login disabled, the deploy identity is restricted to one forced command, SOPS secrets are asserted to be owner-only `0400`, and firewall exposure is generated from explicit port lists with tests.

The main gap is observability coverage: desktop journal shipping is enabled fleet-wide, but the Loki source allowlist appears to exclude the desktop addresses.

## Findings

### 1. Medium — Desktop logs likely never reach Loki

`modules/roles/common.nix` enables `services.nixlab.logShipping` on every host and points it at `r730xd` on `192.168.1.2`. `modules/features/loki.nix` builds `lokiSources` from `host.ip` and keeps only addresses beginning with `192.168.1.`. On `navi` and `oryx`, `host.ip` is a Tailscale address (`100.x`); their LAN addresses are the separate `lanIp` values (`192.168.2.252` and `192.168.2.253`) in `modules/features/networking-options.nix`.

The rendered rule on `r730xd` therefore allows the server LAN addresses and the gateway, but not the desktops. Because the configured push URL is the `192.168.1.2` LAN address, the desktops' journal traffic is likely dropped at the firewall.

Impact: desktop `sshd`, `sudo`, and service logs are missing from Loki, and the comment that "every host ships its journal" is not true. This is a monitoring blind spot, not a direct compromise.

Recommendation: include `lanIp` when present, or explicitly disable log shipping on desktops and update the documentation. Keep the rule to exact fleet addresses; do not widen it to a subnet. Add an evaluation check that every host with `logShipping.enable` has a matching source in the Loki rule.

### 2. Low — Documentation describes the old Loki rule

`docs/NETWORKING.md` and `docs/KNOWN-GAPS.md` (KG-18) still say the Loki rule allows the whole LAN `/24`. The current `loki.nix` restricts the rule to fleet LAN hosts. Update the docs so the risk assessment matches the code; otherwise a future reviewer may treat a fixed issue as open or assume broader exposure than exists.

### 3. Low — SOPS policy lives in three places

`.sops.yaml`, `sopsApprovedFiles` in `modules/features/sops.nix`, and `scripts/sops_policy.py` must agree. The CI check makes divergence fail closed, which is the right default, but the triplication is a maintenance risk. Keep the check; consider generating the Nix and Python views from one source only if drift becomes common.

## KISS/DRY notes

- `mkHost`, the common module list, `mkSecret`, and `reverse-proxy-backends.nix` keep host and service definitions reasonably DRY.
- The Loki fix should stay small: derive the source list from existing fleet metadata and add one assertion. Avoid a new abstraction or a broad CIDR exception.
- The security assertions are valuable because they fail evaluation, not just documentation. Prefer extending an existing assertion over adding a parallel policy file.

## Suggested follow-up PR

1. Fix the Loki source list to cover every host that ships logs.
2. Update `docs/NETWORKING.md` and KG-18 to match the current rule.
3. Add an evaluation check that log-shipping hosts are represented in the Loki firewall sources.
