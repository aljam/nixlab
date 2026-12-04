# Code review: NVIDIA driver is never enabled on oryx (2026-12-04)

Revision reviewed: `origin/main` after the Secure Boot merge (#966).

Review order follows `AGENTS.md`: security first, then KISS, then DRY. Scope: the owner wants the NVIDIA GPU available for gaming on `oryx`. While checking NVIDIA behaviour before enabling Secure Boot, the driver turned out not to be loaded at all.

## Summary

| ID | Severity | Type | Title | Status |
| --- | --- | --- | --- | --- |
| N1 | MEDIUM | Correctness | `hardware.nvidia` is configured but `services.xserver.videoDrivers` has no `nvidia`, so the driver never loads | Draft pull request, `oryx` only |
| N2 | LOW | Security | The proprietary module is unsigned and the closed-source driver widens the kernel attack surface | Accepted, noted |
| N3 | INFO | Correctness | PRIME sync is an X server setting, so Wayland sessions may not use the GPU as intended | Open, needs a test on the machine |

## N1. MEDIUM: the driver never loads

- Evidence:
  - `modules/hardware/system76-laptop.nix` sets `hardware.nvidia` (proprietary, `open = false`, modesetting, persistenced, power management, PRIME sync with bus IDs), blacklists `nouveau`, adds `nvidia-drm.modeset=1`, and exports `GBM_BACKEND=nvidia-drm` and `__GLX_VENDOR_LIBRARY_NAME=nvidia`.
  - `nixos/modules/hardware/video/nvidia.nix` only acts when `"nvidia"` is in `services.xserver.videoDrivers`. An evaluation of `main` gives `["modesetting","fbdev"]` and `hardware.nvidia.enabled = false`.
  - `lspci -k` on the machine shows the RTX 4070 Max-Q with no `Kernel driver in use`, `lsmod` has no `nvidia` module, and only `i915` is loaded.
  - History: `videoDrivers = [ "nvidia" ]` was removed from the oryx configuration in `bac676d1` (2026-07-28, "Refactor oryx configuration for improved setup") and never moved into the hardware module. `docs/hosts/oryx.md` and the comment in `hosts/oryx/gaming.nix` still describe the driver as active, and the health-check section tells you to run `nvidia-smi`.
- Impact: games and GPU workloads run on the Intel GPU. Because `nouveau` is blacklisted, the NVIDIA GPU has no driver at all. The environment variables above point at a driver that is not installed.
- Fix (this pull request): one line, `services.xserver.videoDrivers = [ "nvidia" ];`, next to the settings that depend on it. Only `oryx` imports this module.
- Left open: choosing between PRIME sync and offload (N3), and `open = true` for this GPU generation. Both are separate decisions.

## N2. LOW: unsigned proprietary module

- Evidence: the NVIDIA kernel module is out of tree and not signed with the Lanzaboote keys. Secure Boot only covers the boot chain: with the CachyOS kernel, `/sys/kernel/security/lockdown` reads `[none]` with Secure Boot enabled on `navi`, so unsigned modules still load.
- Impact: the driver is a large closed-source kernel component, which is a risk the project accepts for gaming. If lockdown were ever enabled, the kernel would refuse the module and the machine would fall back to the Intel GPU.
- Fix: none. Check `cat /sys/kernel/security/lockdown` and `nvidia-smi` after the first boot with Secure Boot on.

## N3. INFO: PRIME sync under Wayland

- Evidence: `hardware.nvidia.prime.sync.enable` writes X server configuration. `docs/hosts/oryx.md` mentions both Plasma and Hyprland sessions.
- Impact: in a Wayland session the compositor picks the render GPU, so sync mode may not apply. Sync also keeps the NVIDIA GPU powered, which costs battery.
- Fix: none now. If games stay on the Intel GPU in a Wayland session after this change, switch to PRIME offload in a separate pull request.

## Risks not tested here

- The userspace `nvidia-x11-620.73.04` builds in the sandbox. The kernel module against kernel 7.3.7 (CachyOS) does not: the sandbox cannot build the CachyOS kernel, so the module compiles for the first time on `oryx`. A failure stops the rebuild before anything changes.
- Black screen or missing display after a boot with the driver: choose the previous generation in the systemd-boot menu.
- External displays depend on the HDMI and DisplayPort wiring through the NVIDIA GPU (`docs/hosts/oryx.md`).

## Validation

- `nix eval` on `oryx` with the change: `hardware.nvidia.enabled = true`, package `620.73.04`, kernel `7.3.7`, `toplevel.drvPath` evaluates.
- `nix build` of `hardware.nvidia.package` (userspace): succeeds.
- `nix fmt`: no changes.
- Not run: kernel module build, boot, graphics tests.
