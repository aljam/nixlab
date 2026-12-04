# Troubleshooting

Symptoms, likely causes, diagnostic commands and remediation for the failures this repository can produce. Diagnostic commands are read-only unless marked. Commands that change state or can destroy data carry a label and an explanation of the impact before the command.

Host-specific failure tables are in [`hosts/`](HOSTS.md#roles) and are not repeated here. Alert-driven procedures are in [`runbooks/alert-runbook-map.md`](runbooks/alert-runbook-map.md). Ten runbook files are placeholders ([KG-15](KNOWN-GAPS.md#kg-15-ten-placeholder-runbooks)); this page covers the same ground until they are written.

## Contents

- [Triage](#triage)
- [Flake evaluation failures](#flake-evaluation-failures)
- [Build failures](#build-failures)
- [NixOS activation failures](#nixos-activation-failures)
- [Systemd service failures](#systemd-service-failures)
- [Deploy failures](#deploy-failures)
- [Networking and DNS](#networking-and-dns)
- [Reverse proxy and TLS](#reverse-proxy-and-tls)
- [Secret decryption failures](#secret-decryption-failures)
- [SOPS and key rotation issues](#sops-and-key-rotation-issues)
- [Cachix and cache issues](#cachix-and-cache-issues)
- [Monitoring and alerting](#monitoring-and-alerting)
- [When to stop and escalate](#when-to-stop-and-escalate)

## Triage

Start on the affected host, or on your workstation for evaluation and build problems.

```bash
# Which revision is running and was it the last one deployed?
nixos-version --configuration-revision
readlink /run/current-system

# What is failing right now?
systemctl --failed
journalctl -p err -b --since '-1h' --no-pager | tail -n 50

# Did last night's automatic upgrade work?
systemctl list-timers 'nixos-upgrade*'
journalctl -u nixos-upgrade.service -n 80 --no-pager

# Resources
df -h / /nix /mnt/media 2>/dev/null     # skip paths that do not exist on this host
free -h
```

Rule of thumb: if it broke at about 04:00 to 04:30, suspect the nightly upgrade. If it broke during a deploy, suspect that revision. If nothing changed, suspect an external dependency: pfSense, DNS, an upstream image, a certificate or a disk ([Networking](NETWORKING.md#risk-register)).

## Flake evaluation failures

| Symptom | Likely causes | Diagnose | Remediate |
|---|---|---|---|
| `error: ... not found` for a file you just created | Flakes see only files tracked by Git | `git status --short` | `git add <file>` (staging is enough) |
| `Failed assertions:` listing a message | A policy assertion rejected the configuration. Examples: auto-upgrade disabled or `allowReboot` true, an unauthorised root-owned secret, a secret owner that is not a declared user, a substituter that is not HTTPS, port 6881 closed. Full list in [Security](SECURITY.md#policy-assertions) | Read the message; it names the option. `nix eval .#nixosConfigurations.<host>.config.<option>` | Fix the configuration. Do not remove an assertion to make a build pass |
| `attribute '<name>' missing` or `The option ... does not exist` | Option renamed, removed, or module not imported on that host | `nix flake check --show-trace` | Find the importing role in [Hosts](HOSTS.md#roles) and [Modules](MODULES.md#enablement-patterns) |
| `infinite recursion encountered` | A module reads `config.<x>` inside the definition that produces `x` | `nix eval --show-trace` | Narrow the reference or use `lib.mkIf` on the condition, not on the value |
| `error: cannot write modified lock file` or the lock file changes after evaluation | `flake.lock` does not match `flake.nix`. On `main` the `pulsemeeter` input is declared but not locked ([KG-01](KNOWN-GAPS.md#kg-01-flakelock-is-missing-the-pulsemeeter-pin)) | `git diff --stat flake.lock` after a run | Do not commit a lock change you did not intend. Decide it as a separate lock update ([Updates](UPDATES.md#review-a-lock-file-update)) |
| `error: unable to download '<url>': HTTP error 403` or rate limit | Unauthenticated GitHub API use when fetching inputs | `nix flake metadata` | Set `access-tokens = github.com=<token>` in your user `nix.conf`. Never commit it |
| `hash mismatch in fixed-output derivation` | An upstream source changed under the same URL or version | The error shows `specified` and `got` | Update the pinned hash in the module that fetches it and review the new source before trusting it |
| `nix flake check` passes locally but CI `nix-check` fails | Different `nixpkgs` revision (stale local lock), uncommitted files, or a different host evaluated | Compare `git status`, `nix flake metadata` | Commit, then rerun the exact workflow command ([Testing and CI](TESTING-AND-CI.md#github-workflows)) |

Evaluate a single host without building anything:

```bash
nix eval --raw .#nixosConfigurations.<host>.config.system.build.toplevel.drvPath --show-trace
```

## Build failures

Build failures are not seen on pull requests: `ci.yml` evaluates hosts on PRs and builds them only on `main` and manual runs ([Coverage limits](TESTING-AND-CI.md#coverage-limits)). A failure therefore often appears after merge, in `build-hosts`, or on a host during the nightly upgrade.

| Symptom | Likely causes | Diagnose | Remediate |
|---|---|---|---|
| `build-hosts` job red for one host | A package fails to build, or a VM check fails (`nix flake check` in `security.yml`) | Open the failed job; reproduce with `nix build -L .#nixosConfigurations.<host>.config.system.build.toplevel` | Fix forward through a PR, or revert the offending commit ([Contributing](CONTRIBUTING.md#required-validation)) |
| `build of ... failed` with a compiler error | Upstream package broken at this `nixpkgs` revision, often after a lock update | `nix log <drv path>` | Revert the lock update, or pin the single input back |
| `No space left on device` during a build | `/nix/store`, `/tmp` or the build directory is full | `df -h /nix /tmp`; `nix path-info -Sh /run/current-system` | See the destructive step below. Free space before retrying |
| Build is very slow and compiles large packages | Cache miss, so the closure is not in any configured cache | Look for `building '/nix/store/...'` of large derivations in `nix build -L` output | [Cache misses](#cachix-and-cache-issues). Run `cache-warm.yml` after a merge |
| VM test fails or hangs | No KVM (software emulation is very slow), a real regression, or a timeout | `ls -l /dev/kvm`; rerun `nix build -L .#checks.x86_64-linux.<name>` | Fix the regression, or see [Run tests locally](TESTING-AND-CI.md#run-tests-locally) |
| `inkling-inference` or CUDA build fails on `r730` | Tesla P40 needs CUDA 12.9 and `sm_61`; newer CUDA drops support | `nix build -L` log | [`hosts/r730.md`](hosts/r730.md#inkling-inference) |

Destructive step, free store space. This permanently deletes store paths that no GC root references and any generation you remove. Prefer the scheduled collection (`nixlab-nix-gc.timer`, on hosts that enable `modules.features.nix-gc`) and review what it will remove first.

```bash
# Read-only: which generations exist
sudo nix-env --list-generations -p /nix/var/nix/profiles/system

# DESTRUCTIVE: deletes unreferenced store paths. Old generations remain pinned, so this may free little.
sudo nix-store --gc
```

Never run `scripts/cachix-hygiene.sh` as a diagnostic. A defect makes it run `nix store gc` ([KG-02](KNOWN-GAPS.md#kg-02-cachix-hygienesh-runs-nix-store-gc)).

## NixOS activation failures

Activation is `switch-to-configuration`. It runs through `nixos-rebuild switch`, `deploy-rebuild` or the nightly `nixos-upgrade.service`.

| Symptom | Likely causes | Diagnose | Remediate |
|---|---|---|---|
| `nixos-upgrade.service` failed overnight | Evaluation or build failed, network or GitHub unreachable, disk full | `journalctl -u nixos-upgrade.service -b --no-pager`; `systemctl status nixos-upgrade.service` | The host stays on its previous generation. Fix the cause, or revert `main`. Do not disable the timer; an assertion forbids it |
| "the following units failed" after `switch` | A service that was restarted did not come back, for example PostgreSQL, a container, a timer with a bad `OnCalendar` | `systemctl --failed`; `journalctl -u <unit> -b` | [Systemd service failures](#systemd-service-failures). Roll back if the host is unusable |
| `switch` hangs on a service stop or restart | A service ignoring `SIGTERM`, a mount that will not unmount, a container that does not stop | `systemctl list-jobs`; `journalctl -f` in a second session | Wait for the unit timeout. Do not power-cycle during activation |
| Switched, but behaviour did not change | Kernel, initrd or some unit changes need a reboot (`allowReboot = false`) | `nix store diff-closures /run/booted-system /run/current-system` | Reboot in a window you control |
| Activation reports a secrets or user error | The `sops-nix` step failed ([Secret decryption failures](#secret-decryption-failures)) | `journalctl -b \| grep -i sops`; `ls -l /run/secrets` | See below |
| Locked out after activation | Firewall, SSH or user change. `users.mutableUsers = false`, and the `aljam` password comes from a SOPS secret needed at user creation | Use the console | Boot an earlier generation from the boot menu, or `sudo nixos-rebuild switch --rollback` on the console |
| Wrong host rebuilt | `nixos-rebuild` used the machine hostname | `hostname`, `nix eval .#nixosConfigurations --apply builtins.attrNames` | Pass `--flake .#<host>` explicitly |

Test a change on the host without making it the boot default, as a wheel user. This activates the new configuration now but a reboot returns to the previous generation:

```bash
sudo nixos-rebuild test --flake .#<host>        # activates; not added to the boot menu
sudo nixos-rebuild dry-activate --flake .#<host> # builds and shows what would change; does not activate
```

Roll back ([Deployment](DEPLOYMENT.md#roll-back)):

```bash
sudo nixos-rebuild switch --rollback             # CHANGES THE RUNNING SYSTEM to the previous generation
```

A rollback does not undo data changes and the nightly upgrade reapplies `main`, so fix `main` as well.

## Systemd service failures

```bash
systemctl status <unit>                      # state, last exit, recent log lines
journalctl -u <unit> -b --no-pager | tail -n 100
systemctl cat <unit>                         # the unit file as generated by NixOS
systemctl list-dependencies <unit>           # what it requires and orders after
systemd-analyze verify /etc/systemd/system/<unit>
systemd-analyze security <unit>              # exposure score; hardened units score low
```

| Symptom | Likely causes | Check | Remediate |
|---|---|---|---|
| `Failed with result 'exit-code'` straight after start | Configuration error, missing file, wrong permissions on a secret | `journalctl -u <unit>`; `ls -l /run/secrets/<name>` | Fix the option. Secret owner and group come from `mkSecret` |
| `Failed to set up mount namespacing` or `permission denied` for a path that exists | Hardening (`ProtectSystem`, `ReadWritePaths`, `PrivateTmp`) blocks a path | `systemctl cat <unit>`; `systemd-analyze security <unit>` | Add the path to the module's `ReadWritePaths`; do not remove hardening |
| `Result: timeout` on a oneshot | A dependency such as the database or network is not up | `systemctl list-dependencies <unit>` | Fix ordering with `after` and `requires` |
| A container service restarts in a loop | Image pull failed, port conflict, mutable `:latest` image changed ([KG-25](KNOWN-GAPS.md#kg-25-mutable-container-image-tags)) | `journalctl -u podman-<name>`; `podman ps -a`; `podman logs <name>` | Pin or roll back the image tag in the module |
| A timer never fires | Persistent timer ignored, `OnCalendar` wrong | `systemctl list-timers --all` | Fix the schedule |
| Service fails only after a restart of a secret | `restartUnits` names a unit that does not exist ([KG-11](KNOWN-GAPS.md#kg-11-restartunits-names-that-may-not-match-actual-units)) | `systemctl status <named unit>` | Restart the real unit by hand and correct the name |
| PostgreSQL, Synapse or PeerTube cannot connect | Certificate, firewall, `pg_hba` or password | [`hosts/r820.md`](hosts/r820.md#common-failure-modes) | See the table there |
| Radio, media or monitoring service fails | Host-specific | [`hosts/r730xd.md`](hosts/r730xd.md#common-failure-modes) | |
| Inkling or fan control fails | GPU, IPMI or two fan controllers writing one register ([KG-06](KNOWN-GAPS.md#kg-06-two-fan-controllers-write-the-same-ipmi-register-on-r730)) | [`hosts/r730.md`](hosts/r730.md#common-failure-modes) | |

Restarting a unit is a state change. Restart one unit at a time and read the journal first. Restarting PostgreSQL on `r820` interrupts Matrix and PeerTube until it returns.

## Deploy failures

| Symptom | Cause | Check and fix |
|---|---|---|
| `deploy` stops before any SSH connection | Dirty tree, `HEAD` not equal to `origin/main`, or `nix flake check` failed | Commit or stash, `git fetch origin`, `git status -sb`, fix the check ([Deployment](DEPLOYMENT.md#plan)) |
| `Permission denied (publickey)` | Wrong private key or the host does not authorise it | `ls -l ~/.ssh/nixlab_deploy`; `NIXLAB_DEPLOY_KEY`; the public key is `secrets/deploy_authorized_key.pub` |
| `Host key verification failed` | The app uses `BatchMode`, which cannot ask | Connect once with your normal user, or add the host to `known_hosts`. Compare fingerprints out of band |
| `Could not resolve hostname` | The operator machine cannot resolve `r820`, `r730` or `r730xd`. The repository provides no SSH config | Use `getent hosts r820`. Open question in [Deployment](DEPLOYMENT.md#prerequisites) |
| Command rejected by the host | The forced command accepts only `deploy-rebuild switch <40-hex hash>`, and the hash must be the current tip of `main` | Push first. `git rev-parse HEAD` must equal `git ls-remote origin refs/heads/main` |
| `--target-host root@<host>` fails | Root SSH login is disabled | Use `nix run .#deploy` or rebuild as a wheel user ([Host onboarding](HOST-ONBOARDING.md)) |
| A typo in a host name passes `deploy-plan` | It does not validate arguments | Read the printed host list |

## Networking and DNS

Map the path first: client, LAN switch, pfSense (gateway, DNS, HAProxy, Tailscale subnet router), server nftables, service. pfSense is not in this repository ([KG-34](KNOWN-GAPS.md#kg-34-gateway-configuration-is-outside-the-repository)), so its rules cannot be diagnosed from the flake.

```bash
# On the server
ip -br address; ip -4 route
ss -tlnp | grep ':<port>'                   # is the service listening, and on which address?
sudo nft list chain inet nixos-fw input-allow
resolvectl status; getent hosts <name>
ping -c 3 <gateway>                         # the gateway address is networking.fleet.proxy.ip
```

| Symptom | Likely causes | Check | Remediate |
|---|---|---|---|
| Service up but unreachable from another host | The nftables rule restricts the source address, or the service binds to localhost | `ss -tlnp`; `sudo nft list chain inet nixos-fw input-allow` | Fix the rule in the module. See [Direct exposure exceptions](NETWORKING.md#direct-exposure-exceptions) |
| Unreachable from the proxy only | Rule allows the proxy source address; address in `networking.fleet.proxy` differs from reality | `nix eval .#nixosConfigurations.<host>.config.networking.fleet --json \| jq` | Correct the address through a PR |
| Name does not resolve | DNS is the gateway. Servers use static addressing, IPv6 is off | `resolvectl query <name>`; `dig @<gateway> <name>` | Fix at the gateway. The repository sets servers to use it |
| Reachable by IP, not by name | Resolver or search domain | `resolvectl status` | As above |
| Desktops cannot reach monitored servers, or Prometheus cannot scrape desktops | Tailscale routing or NAT ([`monitoring-tailscale-nat.md`](monitoring-tailscale-nat.md)) | `tailscale status`, `tailscale netcheck` | Check the subnet-router advertisement on pfSense |
| Desktop firewall rule seems ignored | Desktops use the iptables backend, which ignores `extraInputRules` (the inert rules were removed by #931) ([KG-17](KNOWN-GAPS.md#kg-17-inert-desktop-nftables-rules)) | `sudo iptables -S nixos-fw` | See [Desktop firewall](NETWORKING.md#desktop-firewall) |
| Loki clients cannot ship logs | Source not in `allowedLokiHosts`, or plaintext HTTP path blocked | [`runbooks/loki-remote-access-firewall.md`](runbooks/loki-remote-access-firewall.md) | See [Loki](NETWORKING.md#loki) |

More commands: [Networking](NETWORKING.md#diagnostic-commands).

## Reverse proxy and TLS

HAProxy and the public certificates run on pfSense, which is outside this repository. Inside the repository you can verify what the origin hosts expose and what the public edge returns.

```bash
# What the public edge returns (sends real requests to public hostnames)
curl -sSI https://<public-hostname> | head -n 15
openssl s_client -connect <public-hostname>:443 -servername <public-hostname> </dev/null 2>/dev/null | openssl x509 -noout -subject -enddate

# The repository's own check, against the inventory
bash scripts/check-public-endpoints.sh docs/public-endpoints.json

# The origin directly (from a host the nftables rule allows)
curl -sS -o /dev/null -w '%{http_code}\n' http://<backend-ip>:<port>/
```

| Symptom | Likely causes | Check | Remediate |
|---|---|---|---|
| `PublicEndpointDown` alert | Backend down, pfSense/HAProxy issue, DNS, or the endpoint legitimately returns 401 or 302 while Blackbox accepts only 200 ([KG-36](KNOWN-GAPS.md#kg-36-blackbox-probes-accept-only-http-200)) | Compare the inventory in `docs/public-endpoints.json` with the real response | Backend: [Systemd service failures](#systemd-service-failures). Gateway: outside the repository |
| `PublicCertificateExpiringSoon` or `...Critical` | Certificate renewal on pfSense failed | `openssl ... -enddate` as above | Renew on pfSense. Not managed here |
| `edge-security.yml` fails | Missing HSTS, TLS older than 1.2, status not as expected, or the host is down | Run the script above | Fix the gateway header or backend |
| `PostgreSQLTLSVerificationFailed` or `PostgreSQLCertificateExpiring*` | The PostgreSQL certificate on `r820` expired, was replaced, or has two writers ([KG-05](KNOWN-GAPS.md#kg-05-postgresql-tls-certificate-has-two-writers)) | [`hosts/r820.md`](hosts/r820.md#tls-certificate) | `scripts/deploy-postgres-cert.sh` is the documented installer. Read it before use |
| Public service exposed more widely than intended | Direct port exposure, not through HAProxy | `ss -tlnp`; [Direct exposure exceptions](NETWORKING.md#direct-exposure-exceptions) | Check [Public services](NETWORKING.md#public-services). Fix the rule through a PR |

## Secret decryption failures

Symptoms: a service fails with a missing or unreadable file under `/run/secrets`, a build warning about a missing key, or activation errors from `sops-nix`.

```bash
# On the host. Read-only; shows names and owners, not values.
ls -l /run/secrets/
journalctl -b --no-pager | grep -i 'sops'
sudo ssh-keygen -l -f /etc/ssh/ssh_host_ed25519_key.pub   # fingerprint only. Never print the private key
```

| Symptom | Likely causes | Diagnose | Remediate |
|---|---|---|---|
| No `/run/secrets/<name>` after activation | The host is not a recipient of that file, or the host SSH key changed | Compare [Who can decrypt what](SECRETS.md#who-can-decrypt-what) with the host. The host-key fingerprint above must match the recipient entry's source key | [Replace or rebuild a host](SECRETS.md#replace-or-rebuild-a-host) |
| Evaluation succeeds but the service lacks a secret | The secret is declared on the wrong host, or the file name differs | `nix eval .#nixosConfigurations.<host>.config.sops.secrets --apply builtins.attrNames` | Fix the declaration and rerun the SOPS checks ([Enforcement](SECRETS.md#enforcement)) |
| Service cannot read its secret | Owner or group does not match the service user, or mode `0400` with the wrong owner | `ls -l /run/secrets/<name>`; `systemctl cat <unit>` for `User=` | Correct `owner` and `group` in the `mkSecret` call |
| Assertion about root-owned secrets | The secret is `root` owned and not in `roles.security.sopsAllowedRootSecrets` | The assertion text | Prefer an unprivileged owner. Follow [Root-owned secrets](SECRETS.md#root-owned-secrets) |
| `aljam` cannot log in or `sudo` fails after a rebuild | The password hash secret did not decrypt at user creation; `mutableUsers` is false | Console access; `journalctl -b \| grep -i sops` | Boot a previous generation. If the host key is lost, recover through the console; not tested in the repository ([KG-08](KNOWN-GAPS.md#kg-08-no-secret-rotation-schedule-or-inventory-of-record)) |
| `sops-recovery` check or script fails | `.sops.yaml` and the files no longer agree, or a host recipient is missing | `bash scripts/sops-recovery-drill.sh --all` (keyless, non-decrypting); `nix build -L .#checks.x86_64-linux.sops-recovery` | [Recovery drill](SECRETS.md#recovery-drill) |
| The `--decrypt` form of the drill fails | You lack a private key for that file | Expected on a machine that is not a recipient | Run it only where your operator key exists. Never paste its output anywhere |

Do not run `sops -d` on a terminal that is recorded, shared, or captured by logs. `AGENTS.md` forbids reading `secrets/**` and `.sops.yaml` from automated tooling.

## SOPS and key rotation issues

| Symptom | Likely causes | Diagnose | Remediate |
|---|---|---|---|
| After adding a recipient, the new host still cannot decrypt | Files were not re-encrypted. A recipient list in `.sops.yaml` alone changes nothing; the file must be updated with `sops updatekeys` | `bash scripts/sops-recovery-drill.sh --host <host>` | [Add a host recipient](SECRETS.md#add-a-host-recipient) |
| CI `security-invariants` fails after a SOPS change | `.sops.yaml`, `sopsApprovedFiles` in `modules/features/sops.nix` and `scripts/sops_policy.py` disagree ([KG-13](KNOWN-GAPS.md#kg-13-sops-policy-is-defined-in-three-places)) | Run the scripts from [Recipient audit](SECRETS.md#recipient-audit) locally | Update all three together |
| A rotated secret does not reach the service | `restartUnits` does not match the real unit, or the service reads the secret once at start | `systemctl status <unit>`; journal | Restart the unit explicitly after verifying the new value works |
| Rotation done, old value still valid elsewhere | The credential exists in the application itself (database role, API key at the provider) | Check the system the secret authenticates to | Rotate there too ([Rotate a secret](SECRETS.md#rotate-a-secret), [`security/rotate-peertube-db-password.md`](security/rotate-peertube-db-password.md)) |
| Suspected leak | A decrypted value, key, or token appeared in a log, issue, PR, chat or screenshot | n/a | Treat as compromised. [Suspected exposure](SECRETS.md#suspected-exposure), [`runbooks/sops-secret-compromise.md`](runbooks/sops-secret-compromise.md) |
| Stale secrets for removed features | Encrypted files still hold values for removed Qwen, mail and pgAdmin features | Owner review | Cleanup is an owner action ([Pending changes](PENDING-CHANGES.md)) |

## Cachix and cache issues

Authoritative detail: [Cachix](../CACHIX.md#cache-misses) and [Troubleshooting table](../CACHIX.md#troubleshooting).

| Symptom | Likely causes | Diagnose | Remediate |
|---|---|---|---|
| Hosts compile things CI built | Different `nixpkgs` revision, different system, missing push, or the path is not signed by a trusted key | `nix path-info --store https://aljam.cachix.org <path>` | [Cache misses](../CACHIX.md#cache-misses). Run `cache-warm.yml` |
| `warning: ignoring substituter` or `untrusted key` | Substituter not configured, or your user is not trusted. Servers set `nix.settings.substituters` from `modules/features/nix-cache.nix` | `nix config show \| grep -E 'substituters\|trusted'` | Add the substituter and its public key to your user `nix.conf` ([non-fleet machines](../CACHIX.md#use-the-cache-from-a-non-fleet-machine)) |
| Desktop rebuilds the CachyOS kernel | The kernel cache is not in `nix-cache.nix` ([KG-37](KNOWN-GAPS.md#kg-37-desktop-kernel-cache-is-not-configured)) | `nix build` output shows a kernel build | [Desktop kernel cache](../CACHIX.md#desktop-kernel-cache) |
| `cachix push` returns 401 or 403 in CI | Token missing or without push access | Workflow log | Rotate the Cachix token as a secret ([Cachix](../CACHIX.md#credentials)) |
| Push step skipped on a PR | By design | | None |
| Binary cache download fails or is slow | Network, Cachix outage, or cache eviction | `curl -sI https://aljam.cachix.org/nix-cache-info` | Retry; fall back to building |
| Hygiene report deletes store paths | Defect in `scripts/cachix-hygiene.sh` ([KG-02](KNOWN-GAPS.md#kg-02-cachix-hygienesh-runs-nix-store-gc)) | | Do not run it until fixed |

## Monitoring and alerting

| Symptom | Likely causes | Check | Remediate |
|---|---|---|---|
| Alert does not fire | The rule cannot fire: upstream DNS and DHCP rules have no exporter, and `NixOSRevisionDrift` has an empty `expectedRevision` ([KG-20](KNOWN-GAPS.md#kg-20-alerts-that-cannot-fire)) | [Monitoring](MONITORING.md), [Modules observations](MODULES.md#observations) | Do not rely on those alerts |
| A host-baseline alert fires (`FailedSystemUnits`, `JournalUsageHigh`, `AuditRecordsStale`, `SshHardeningRegression`), or its metrics are missing | The collector failed or has not run since the host activated this revision; the audit directory `/var/log/audit` has no file from the last 24 hours; `sshd -T` does not print `passwordauthentication no`, `kbdinteractiveauthentication no` and `permitrootlogin no`; journal files exceed the 2 GiB limit | `systemctl status nixlab-host-baseline.timer nixlab-host-baseline.service`, `journalctl -u nixlab-host-baseline -b`, `cat /var/lib/node-exporter/textfile/nixlab-host-baseline.prom`, `sudo sshd -T \| grep -iE '^(passwordauthentication\|kbdinteractiveauthentication\|permitrootlogin) '` | Treat `SshHardeningRegression` and `AuditRecordsStale` as security signals first ([Alert runbook map](runbooks/alert-runbook-map.md)). `systemctl start nixlab-host-baseline.service` re-runs the collector safely |
| `nixlab-alert-test` not found | The helper is installed only inside the `alert-delivery` VM test; no host installs it | `command -v nixlab-alert-test` | `nix build -L .#checks.x86_64-linux.alert-delivery` runs the delivery test |
| Alert links to an empty runbook | Placeholder ([KG-15](KNOWN-GAPS.md#kg-15-ten-placeholder-runbooks)) | `wc -c docs/runbooks/<name>.md` | Use [`runbooks/alert-runbook-map.md`](runbooks/alert-runbook-map.md) |
| Monitoring itself is down | `r730xd` is the only monitoring host | [`runbooks/monitoring-outage.md`](runbooks/monitoring-outage.md) | |
| No logs for a host in Loki | Log shipping not enabled or source not allowed | `systemctl status` of the shipper on that host; [Loki](NETWORKING.md#loki) | Fix the option; keep `allowedLokiHosts` narrow |

## When to stop and escalate

Stop changing things and follow [`runbooks/host-compromise-recovery.md`](runbooks/host-compromise-recovery.md) and [`runbooks/incident-severity.md`](runbooks/incident-severity.md) if you see any of: unexpected SSH keys or users, activation of a revision you did not deploy, unknown outbound connections, a secret or key in a public place, or logs that have been cleared. Preserve evidence first ([`runbooks/incident-evidence.md`](runbooks/incident-evidence.md)).
