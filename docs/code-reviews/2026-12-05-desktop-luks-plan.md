# Code review: desktop LUKS reinstall plan (2026-12-05)

Base: `docs/desktop-baseline` (the pull request that adds KG-38), on `ddf9afe`.

Review order follows `AGENTS.md`: security first, then KISS, then DRY. The change is a plan, [`runbooks/desktop-luks-reinstall.md`](../runbooks/desktop-luks-reinstall.md), with no Nix changes. This review lists what I found while checking the plan against the repository, because each item changes the order of the steps.

## Summary

| ID | Severity | Type | Finding | Where handled |
| --- | --- | --- | --- | --- |
| F1 | HIGH | Ordering hazard | Hosts upgrade from `release`, so merging the LUKS configuration before the reinstall breaks the old system's next boot, and leaving the new system on `release` for a night switches it back to the unencrypted configuration | Plan: Ordering rule, Phase 4 |
| F2 | HIGH | Blocker | Secure Boot is enrolled on both desktops, so the stock installer image will not boot | Plan: Phase 0 gate, Phase 4 |
| F3 | MEDIUM | Security | `luksFormat` over an old filesystem leaves the old plaintext in the unwritten blocks, and the old swap holds memory pages | Plan: Phase 2 (`blkdiscard`, zero-fill fallback, secure-erase option) |
| F4 | MEDIUM | Missing state | The SSH host key (SOPS identity), `/var/lib/sbctl` and `/var/lib/tailscale` are not in the flake | Plan: Phase 0.4, Phase 3 |
| F5 | LOW | Fact check | Scripted stage 1 is removed in the pinned nixpkgs, so the initrd is systemd based and unlocks through `systemd-cryptsetup` | Plan: Decisions |
| F6 | LOW | Stale documentation | `secure-boot.md` said the nightly upgrade runs from `main` | Fixed in this change |
| F7 | LOW | Design change | The swap partition's PARTUUID is not in the repository, so swap is a LUKS container with a chosen UUID instead of a random-key swap | Plan: Decisions |

## F1. The merge is the dangerous step

- Evidence: `modules/features/automatic-updates.nix` sets `flake = "github:Aljam/nixlab/release"`, and `docs/UPDATES.md` says CI promotes each passing `main` commit to `release`. `nixos-upgrade.timer` is persistent (nixpkgs `system.autoUpgrade.persistent` defaults to `true`).
- Impact: a merge before the reinstall leaves the old machine with an initrd that waits for a container that does not exist. A new system left on the old `release` goes back to the unencrypted fstab and an initrd without LUKS at the next boot.
- Fix: install from the unmerged branch, stop the timer on the new system, merge, wait for `release` to move, then start the timer.

## F2. Secure Boot blocks the installer

- Evidence: `docs/runbooks/secure-boot.md` enrols keys with `sbctl enroll-keys --microsoft` and recommends a firmware password. The stock NixOS image is not signed with those keys.
- Fix: the gate asks to test the installer boot first, with enforcement off and the keys left enrolled. Phase 4 turns enforcement on again and boots once more, which also proves that the restored `/var/lib/sbctl` still matches the enrolled keys.

## F3. Old plaintext remains

- Evidence: `cryptsetup luksFormat` writes the header and the new data only. The old Btrfs blocks stay readable until overwritten.
- Fix: discard each partition first. The plan says plainly that discard is not a guaranteed erase on an SSD and names the stronger option (`nvme format --ses=1`) with its cost. I did not make it the default because it removes the ESP.

## F4. State outside the flake

- Evidence: `docs/SECRETS.md` says the host's age identity comes from its SSH host key and that a regenerated key cannot decrypt. The Secure Boot keys live in `/var/lib/sbctl`, outside the repository. `fleet.<host>.ip` addresses are declared in the repository, so a new Tailscale node would not match them.
- Fix: carry all three in an archive protected by an `age` passphrase. The installer has no copy of the operator's age key.

## Not changed

- No host configuration. The two per-host pull requests come when the plan is executed, because they need UUIDs chosen first and must not merge early.
- I could not rehearse any of this: the review sandbox has no KVM and no graphical session. The plan says to rehearse in a VM first.
- `/mnt/Games`, `/mnt/Vidya` and `/mnt/Vault` on `navi` stay unencrypted. The owner decided that only the disks holding the operating system and `/home` need encrypting.
- TPM2 unlock, `allowDiscards` and an installer image with the project caches are listed as follow-ups, not part of this plan.

## Validation

- Relative links and heading anchors in `docs/` resolve.
- The UUIDs in the plan match `hosts/navi/hardware-configuration.nix` and `hosts/oryx/hardware-configuration.nix`.
- Reading the pinned nixpkgs source confirms that `randomEncryption` carries a by-partuuid warning (the reason it is not used), that `crypttabExtraOpts` and `allowDiscards` are LUKS device options, and that scripted stage 1 is removed.

## F7. Swap needs no identifier from the host

- Evidence: `hardware-configuration.nix` records only the swap filesystem UUID. The `randomEncryption` option warns that UUIDs and labels are erased on every boot and recommends `by-partuuid`, which only the host can report.
- Fix: swap is a LUKS container like the others. Its UUID is chosen in advance and the passphrase is cached by systemd for the second and third container. The trade-off is that swap contents persist across boots, encrypted. It also keeps hibernation possible as a later, separate change.
