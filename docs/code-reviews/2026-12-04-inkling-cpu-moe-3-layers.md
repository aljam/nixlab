# Code review: Inkling keeps three layers of experts on the CPU, not six (2026-12-04)

Revision reviewed: `67163c4` (`main`, "feat(inkling): raise context to 131072 (#972)").

Review order follows `AGENTS.md`: security first, then KISS, then DRY. One concern: with `cpuMoeLayers = 6` each
generated token is about 30 percent slower than it was before the CPU offload, and GPU 0 now has memory to spare.
The change touches one host (`r730`) and one default value.

## Summary

| ID | Severity | Type | Title | Status |
| --- | --- | --- | --- | --- |
| F1 | INFO | Security | No new exposure: one integer default | Verified |
| F2 | MEDIUM | Operations | Evidence for moving three layers back to GPU 0 | Measured, estimate for the gain |
| F3 | MEDIUM | Operations | GPU 0 out-of-memory risk and rollback | Margin computed, one-line rollback |
| F4 | LOW | KISS and DRY | One default, comment and docs updated | Implemented |
| F5 | LOW | Operations | Untested on the host | Owner validation after deploy |

## F1. INFO: Security surface is unchanged

- Only the argument of an existing flag changes (`--n-cpu-moe 6` becomes `--n-cpu-moe 3`). No port, capability,
  sandbox setting or secret changes.

## F2. MEDIUM: Evidence and expected gain

Measured on the host on 2026-12-04 at `contextLength = 131072`, `parallelSlots = 2`, one request at a time:

- Decode with a 38-token prompt: 11.69 and 11.29 tokens/s (86 and 88.6 ms per token). Before the CPU offload, the
  first request after the 2026-11-28 boot decoded at 16.68 tokens/s (59.95 ms per token).
- During decode both GPUs are about 33 percent utilized, so for roughly 30 percent of each token neither GPU is
  working. That fits the CPU computing the experts of six layers.
- Prompt processing is not slower than before the offload (119 tokens/s against 101 to 105 tokens/s on 25.5K and
  29.5K-token prompts), so this change targets decode only.
- Layers 0 to 5 run once per token, so the extra 26 to 29 ms per token is the cost of six single-pass layers, or
  about 4.5 ms per layer if it is split evenly. This is an assumption: the GPU to CPU hand-offs between layers
  are part of that cost too.
- Estimate: three layers back on the GPU saves about 13 ms per token, so short-context decode moves from about
  86 to 88.6 ms down to about 73 to 76 ms (from 11.3 to 11.7 tokens/s up to about 13.2 to 13.7). If the measured
  gain is under about 6 ms per token (below 12.5 tokens/s), the assumption is wrong and the change is not worth
  keeping.

## F3. MEDIUM: GPU 0 memory and rollback

- GPU 0 holds 18,739 MiB of 24,576 MiB at idle, so 5,837 MiB are free, and the reading did not move during a 25K-token
  prompt. GPU 1 should not be affected: layers 0 to 5 are the first layers of the split, so they should sit on GPU 0
  whichever way `tensorSplit` is read.
- The six CPU layers account for about 5.2 GiB of shared (memory-mapped) pages in `top`, so one layer is
  between 0.7 GiB (the figure in the CPU offload review) and 0.87 GiB. Three layers are 2.1 to 2.6 GiB, which
  leaves 3.1 to 3.6 GiB free on GPU 0.
- Failure mode: if the weights do not fit, `llama-server` exits with a CUDA out-of-memory error at start and
  the unit restarts every 5 seconds. Clients get connection errors until it is fixed.
- Rollback: set `cpuMoeLayers` back to `6` (revert this PR) and deploy with `nix run .#deploy -- r730`, or wait
  for the nightly upgrade.
- Not proposed: `cpuMoeLayers = 0`. It needs about 4.2 to 5.2 GiB on GPU 0 out of 5.7 GiB free, and with no
  tensor overrides llama.cpp turns on pipeline parallelism, which reserves larger compute buffers on both GPUs.
- Not proposed: a larger `contextLength`. This change spends the free memory of GPU 0, and the limit at 131072 is
  GPU 1 (1.8 GiB free), which this PR does not change.

## F4. LOW: KISS and DRY

- One default changes in `modules/features/inkling-inference.nix`, with the comment updated. The host table and the
  troubleshooting row in `docs/hosts/r730.md` follow it. No new option, flag or abstraction.
- The troubleshooting row no longer says `0` is a safe fallback, because at 131072 tokens it may not fit.

## F5. LOW: Validation limits

- Evaluated the module with the pinned `nixpkgs` `lib`: the start script contains `--n-cpu-moe 3` and the rest
  of the command line is identical to `main`. `nixfmt` reports the file as formatted.
- Not run: the host build and any GPU run. The sandbox has no GPU.

## Rollout and checks after deploy

1. Merge. Hosts upgrade overnight; the restart reloads the model (start timeout 15 minutes) and clients see
   errors meanwhile.
2. `journalctl -u inkling-inference -b` should show expert tensor overrides for blocks 0 to 2 only, and no
   `out of memory`.
3. `nvidia-smi` when idle: GPU 0 should read about 20,900 to 21,400 MiB (it read 18,739 MiB) and GPU 1 about
   22,755 MiB. If GPU 0 reads above 23,000 MiB, set `cpuMoeLayers` to `4`.
4. Rerun the timing script. Success: short-prompt decode at or above 12.5 tokens/s and no drop in the 25K-token
   prefill rate (119 tokens/s before). Otherwise revert.
