# Code review: Inkling uses CPU and RAM next to the GPUs (2026-12-04)

Revision reviewed: `42ee087` (`main`, "ci(updates): hosts pull a CI-verified release branch (#954)").

Review order follows `AGENTS.md`: security first, then KISS, then DRY. One concern: `inkling-inference` runs
every layer on the two Tesla P40 GPUs, so the CPUs and system RAM of `r730` stay idle while a prompt runs.
The request is to let the CPU and RAM take part. The change touches one host (`r730`).

## Summary

| ID | Severity | Type | Title | Status |
| --- | --- | --- | --- | --- |
| F1 | INFO | Security | No new exposure: same unit, same port, same sandbox | Verified |
| F2 | MEDIUM | Operations | Experts in RAM make each token slower than an all-GPU run | Documented, one option to undo |
| F3 | LOW | KISS | One option and one flag; no new service or script | Implemented |
| F4 | LOW | Operations | Untested on the host (GPU path cannot run in CI) | Owner validation after deploy |

## F1. INFO: Security surface is unchanged

- The change adds one `llama-server` argument. It opens no port, adds no capability and changes no secret.
- The unit keeps the shared systemd baseline and the GPU-only exceptions (`PrivateDevices = false`,
  `DeviceAllow` for `/dev/nvidia*`). CPU threads and anonymous memory need no extra permission.
- The model is memory-mapped read-only from `/var/lib/inkling-inference`; the experts that stay on the CPU are
  read from that mapping, so the unit needs no new `ReadWritePaths`.

## F2. MEDIUM: What the option does, and what it costs

- Inkling 2 Mini is a mixture-of-experts model with 24 layers and 128 experts per layer (8 active). The
  routed experts hold about 94 percent of the weights; attention and the loop controllers are a small share.
- `--n-cpu-moe N` keeps the expert tensors (`ffn_gate_up_exps`, `ffn_down_exps`; the llama.cpp pattern
  `\.ffn_(up|down|gate|gate_up)_(ch|)exps` covers both names) of the first N layers in system RAM. The CPU
  computes them. Attention and every other layer stay on the GPUs. This is better than lowering
  `--n-gpu-layers`, which would move whole layers, attention included.
- Layers 0 to 5 run once per token. Layers 6 to 17 are a loop core that runs three times per token with
  shared weights, so a CPU-resident layer in that range costs three times the CPU work. The default of 6 stays
  inside the single-pass layers and moves roughly 4 GiB of weights (6 of 24 layers, about 0.7 GiB each at
  Q4_K_M) into RAM.
- Effect: VRAM use never goes up, because weights only move off the GPUs. Speed goes down compared with an
  all-GPU run; the CPU and system RAM bandwidth are slower than a P40. The benefit is VRAM headroom (for
  example a larger `contextLength` in a later PR) and use of idle cores and RAM.
- Impact on the known long-prompt behaviour: OpenCode already cancelled requests while `llama-server` was
  still processing a large prompt (2026-11-28). Prompt processing can get slower with this change. If clients
  time out more often, lower `cpuMoeLayers`.
- Undo: set `modules.features.inklingInference.cpuMoeLayers = 0;` or revert the PR. The argument is omitted at
  `0`, so the unit command line then equals the one on `main`.

## F3. LOW: KISS and DRY

- One typed option (`ints.unsigned`, default 6) and one list that is empty at `0`, built like `cacheArgs`.
- No new module, no abstraction, no change to other hosts. The default lives in the module like
  `contextLength` and `tensorSplit`, because `inkling-inference` is used on one host only.
- Not changed on purpose: `tensorSplit`, `gpuLayers`, `--threads` and `--numa`. Tune those only after
  measuring on the host; `extraArgs` can carry `--threads N` or `--numa distribute` without a code change.

## F4. LOW: Validation limits

- Evaluated the option with the pinned `nixpkgs` `lib`: the generated start script contains
  `--n-cpu-moe 6` by default and omits the flag when `cpuMoeLayers = 0`. The rest of the command line is
  identical to `main`.
- `nixfmt` 1.5.0 reports the file as formatted.
- The flag exists in the pinned llama.cpp tag `b12611` (`common/arg.cpp`, `-ncmoe, --n-cpu-moe N`).
- Not run: `nix flake check`, the host build and any GPU run. The sandbox has no KVM and no GPU. CI builds the
  host; the GPU path needs the owner.

## Rollout and checks after deploy

1. Merge. The flake release branch promotes after CI, and hosts upgrade overnight; a restart of
   `inkling-inference` reloads the model (start timeout 15 minutes) and clients see errors meanwhile.
2. `journalctl -u inkling-inference -b` should show tensors assigned to the CPU buffer type for blocks 0 to 5,
   for example `CPU_Mapped model buffer size`.
3. `nvidia-smi` shows lower memory use on the GPU that holds layers 0 to 5 than before.
4. Send a short and a long prompt from an allowed client; compare time to first token with the previous
   behaviour. If it is worse than acceptable, lower `cpuMoeLayers`.
