# Code review: Inkling context from 96K to 128K tokens (2026-12-04)

Revision reviewed: `526fd26` (`main`, "feat(inkling): raise the context window from 56K to 96K tokens (#970)").

Review order follows `AGENTS.md`: security first, then KISS, then DRY. One concern: after the 96K step the two Tesla
P40 GPUs of `r730` still have free VRAM, and the owner asked to widen the window further. The change touches one value
on one host.

## Summary

| ID | Severity | Type | Title | Status |
| --- | --- | --- | --- | --- |
| F1 | INFO | Security | No new exposure: one number changes | Verified |
| F2 | MEDIUM | Operations | A context that is too large fails the unit at start with a CUDA out-of-memory error | 128K chosen from measured growth; rollback documented |
| F3 | LOW | KISS | Change only `contextLength`; leave split, cache types, slots and batch sizes alone | Implemented |
| F4 | LOW | Validation | Projection from two measurements, not a measurement at 128K | Owner validation after deploy |

## F1. INFO: Security surface is unchanged

`contextLength` only sizes the KV cache and compute buffers of `llama-server`. No port, capability, secret or sandbox
setting changes.

## F2. MEDIUM: VRAM headroom and the choice of 128K

Two `nvidia-smi` readings from `r730`, idle, reported by the owner. Both use 2 slots with a unified KV pool,
`cpuMoeLayers = 6`, `tensorSplit = 1,3` and `q8_0` K and V cache. Only `contextLength` differs.

| Context | GPU 0 used | GPU 1 used |
| --- | --- | --- |
| 57,344 | 11,195 MiB | 14,695 MiB |
| 98,304 | 15,373 MiB | 19,165 MiB |
| Growth for +40,960 tokens | 4,178 MiB | 4,470 MiB |
| Growth per 1,000 tokens | 102.0 MiB | 109.1 MiB |

Projection along that line, in MiB of 24,576:

| Context | GPU 0 used | GPU 0 free | GPU 1 used | GPU 1 free |
| --- | --- | --- | --- | --- |
| 114,688 | 17,044 | 7,532 | 20,953 | 3,623 |
| 131,072 | 18,715 | 5,861 | 22,741 | 1,835 |
| 147,456 | 20,387 | 4,189 | 24,529 | 47 |

Reading of the numbers:

- 131,072 tokens (128K) leaves about 1.8 GiB free on GPU 1, the busier GPU. 147,456 would leave almost nothing and
  is not proposed.
- The growth is about 211 MiB per 1,000 tokens across both GPUs. The 96K review estimated the KV cache at about
  13 KB per token, which does not account for that. The measured growth was the better predictor (see "Measured
  after deploy"). How much of it is KV cache and how much is compute buffer is not known; the `KV buffer size` and
  `compute buffer size` lines of the startup log would show it.
- Earlier project notes recorded compute buffers of 15.7, 20.2 and 24.79 GiB at 64K, 96K and 128K on an earlier
  layout: the same step of about 4.5 GiB for each 32K tokens. The line is straight across this range, which supports
  extending it.
- llama.cpp reserves its compute buffers when the server starts, and an earlier reading during a prompt stayed within
  14 MiB of the idle reading (11,209 and 14,709 MiB against 11,195 and 14,695 MiB). A context that fits at start should keep
  fitting.
- Compute buffers also scale with the micro-batch size. A published model card for a smaller quantization of this
  model advises `-ub 128` to fit 64K on a 16 GB card because the default of 512 spills out of VRAM
  ([model card](https://huggingface.co/fritskarl/Inkling-2-Mini-Unbound-v3-Fast-pi-final-IQ3_M-GGUF)). So do not
  raise `--ubatch-size` on this host at these contexts: it would add several GiB on GPU 1 and likely run it out of
  memory. Lowering it is the next lever for more context, at some cost in prompt speed, and is
  out of scope here.

The model itself supports a window of up to 1M tokens
([model card](https://www.thinkingmachines.ai/model-card/inkling-2-mini/)), so 128K is well inside the supported range.

Failure mode: if the allocation fails, `llama-server` exits with a CUDA out-of-memory error and the unit restarts
every 5 seconds. Clients get connection errors until the value is lowered. Rollback: set `contextLength` back to
`98304` (revert this PR), then deploy with `nix run .#deploy -- r730` or wait for the nightly upgrade.

Effect on use: the two slots share one pool of 131,072 tokens, so two sessions of about 65,000 tokens each can run at
once, and a single prompt can use the whole pool. Prompt processing slows as the prompt grows (see "Measured after
deploy"), so a prompt of that size takes tens of minutes the first time. Later turns reuse the prompt cache.

## F3. LOW: KISS and DRY

Only the default of one existing option changes, plus the comment above it and one table cell in
`docs/hosts/r730.md`. The cache types, `tensorSplit`, `cpuMoeLayers`, `parallelSlots` and batch sizes stay as they
are so a failure can only come from the context.

## F4. LOW: Validation limits

- Evaluated the module with the pinned `nixpkgs` `lib`: the start script contains `--ctx-size 131072`.
- `nixfmt` 1.5.0 reports the file as formatted.
- Not run: `nix flake check`, the host build and any GPU run (no KVM or GPU in the review sandbox).
- The table above extends a line through two measurements. The first start after deploy is the test.

## Rollout and checks after deploy

1. Merge. Hosts upgrade overnight; the restart reloads the model and clients see errors until it is ready.
2. `journalctl -u inkling-inference -b` should show `n_ctx = 131072` (or `n_ctx_seq`) and no `out of memory`.
3. `nvidia-smi` when idle: GPU 1 should show about 22,700 MiB used. If it shows more than 23,500 MiB, lower the value
   to 114688 as a middle step.

## Measured after deploy (r730, 2026-12-04)

Reported by the owner with `nvidia-smi`, the journal and a solo timing script. The prompts are random words, one
request at a time, nothing cached.

| Measure | Result |
| --- | --- |
| Memory at idle, 131,072 tokens | GPU 0: 18,739 MiB. GPU 1: 22,755 MiB. The projection above was 18,715 and 22,741 MiB. |
| Memory during a 25K-token prompt | Unchanged from idle. GPU 1 keeps about 1.8 GiB free. |
| Prompt of 25,019 tokens | 210 s, 119 tokens/s. Decode after it: 10.05 tokens/s (99 ms per token). |
| Prompt of 38 tokens | Decode 11.69 tokens/s (86 ms per token). A repeat run gave 11.29 tokens/s (88.6 ms). |
| Before the CPU offload, first request after a boot (2026-11-28) | Decode 16.68 tokens/s over 32 tokens (59.95 ms per token). |
| Repeat of the 25K-token prefill | Progress lines matched the first run within 1 percent. |

Findings:

- The projection held: the two readings are within 24 MiB of it.
- Prompt processing slows as the prompt grows. The rate shown by the progress lines is 189 tokens/s at 2K tokens,
  148 at 10K and about 92 at 25K. A straight-line fit of time per token against depth, extrapolated past the measured
  25K, gives about 5 minutes for a cold 33K-token prompt, 25 minutes for 98K and 41 minutes for 128K. The measured
  curve bends upward, so these are likely lower bounds.
- Short-context decode is about 30 percent slower than before the CPU offload (11.3 to 11.7 against 16.68
  tokens/s). During decode each GPU is about 33 percent utilized, so for roughly 30 percent of each token neither
  GPU is busy, which fits the CPU computing the experts of six layers. Prompt processing is not slower than before
  (119 tokens/s against 101 to 105 tokens/s on 25.5K and 29.5K-token prompts in the 2026-11-28 journal).
- Clients: OpenCode waits five minutes by default for response headers
  ([OpenCode docs](https://dev.opencode.ai/v1/docs/config/)), and llama-server sends none until the first token is
  ready. A cold prompt above roughly 33K tokens can therefore time out in the client. The provider is configured in
  `users/aljam/modules/core/opencode.nix`, which is not changed by this review.
