# Code review: Inkling context from 56K to 96K tokens (2026-12-04)

Revision reviewed: `4598543` (`main`, "fix(desktops): let Home Manager replace stale backup files (#969)"), which includes
[#962](https://github.com/aljam/nixlab/pull/962) (experts of the first six layers on the CPU) and
[#963](https://github.com/aljam/nixlab/pull/963) (two slots sharing one KV pool).

Review order follows `AGENTS.md`: security first, then KISS, then DRY. One concern: after #962 the two Tesla P40
GPUs of `r730` have large free VRAM, but `contextLength` is still 57,344 tokens. The change touches one value on
one host.

## Summary

| ID | Severity | Type | Title | Status |
| --- | --- | --- | --- | --- |
| F1 | INFO | Security | No new exposure: one number changes | Verified |
| F2 | MEDIUM | Operations | A context that is too large fails the unit at start with a CUDA out-of-memory error | 96K chosen with margin; rollback documented |
| F3 | LOW | KISS | Change only `contextLength`; leave split, cache types, slots and batch sizes alone | Implemented |
| F4 | LOW | Validation | Estimate, not a measurement at 96K | Owner validation after deploy |

## F1. INFO: Security surface is unchanged

`contextLength` only sizes the KV cache and compute buffers of `llama-server`. No port, capability, secret or
sandbox setting changes.

## F2. MEDIUM: VRAM headroom and the choice of 96K

Measured with `nvidia-smi` on `r730` after #962 and #963 were deployed (`contextLength = 57344`, 2 slots with a
unified KV pool, `cpuMoeLayers = 6`, `tensorSplit = 1,3`, K and V cache `q8_0`), reported by the owner:

| GPU | Used | Free of 24,576 MiB |
| --- | --- | --- |
| 0 (`03:00.0`) | 11,195 MiB | 13,381 MiB |
| 1 (`82:00.0`) | 14,695 MiB | 9,881 MiB |

How much VRAM a longer context needs:

- KV cache. Inkling 2 Mini has full attention in 4 of 24 layers (the rest use a 1,024-token window). Layers 11
  and 17 sit in the loop core and keep one KV cache per pass, so about 8 full-attention caches exist. With 8 KV
  heads of width 96 and `q8_0`, that is roughly 13 KB per token, about 0.5 GiB for each extra 40,000 tokens. This
  is derived from the published architecture, not measured. Correction: the later measurement in the
  [128K review](2026-12-04-inkling-context-128k.md) shows memory growing by about 211 MiB per 1,000 tokens, so
  this KV estimate was too low as an explanation of the growth.
- Compute buffers. They also grow with context. Earlier project notes recorded about 15.7 GiB at 64K, 20.2 GiB at
  96K and 24.79 GiB at 128K on an earlier layout, so about 0.14 GiB per 1,000 tokens. Those figures do not match the
  current usage (the whole GPU uses less than that today), so they are treated only as a worst-case slope.

Worst case for 98,304 tokens (+40,960): 40.96 x 0.142 GiB = 5.8 GiB of compute buffer plus 0.5 GiB of KV, all
landing on GPU 1, the busier GPU. That gives about 14.4 + 6.3 = 20.7 GiB of 24 GiB, leaving about 3 GiB free. A
step to 128K in the same estimate gives about 25 GiB on GPU 1, which would fail, and 112K leaves under 1 GiB. 96K is
the largest round step that keeps at least 3 GiB of margin.

Failure mode: if the allocation fails, `llama-server` exits with a CUDA out-of-memory error and the unit restarts
every 5 seconds. Clients get connection errors until the value is lowered. Rollback: set `contextLength` back to
`57344` (revert this PR), then deploy with `nix run .#deploy -- r730` or wait for the nightly upgrade.

Effect on use: the two slots share one pool of 98,304 tokens, so two OpenCode sessions of about 45,000 tokens each
can run at once (was about 28,000 each). A single prompt can use the whole pool. Prompt processing time grows with
prompt length; a longer window does not make short prompts slower.

## F3. LOW: KISS and DRY

Only the default of one existing option changes, plus the comment above it and one table cell in
`docs/hosts/r730.md`. The cache types, `tensorSplit`, `cpuMoeLayers`, `parallelSlots` and batch sizes stay as they
are so a failure can only come from the context.

## F4. LOW: Validation limits

- Evaluated the module with the pinned `nixpkgs` `lib`: the start script contains `--ctx-size 98304`.
- `nixfmt` 1.5.0 reports the file as formatted.
- Not run: `nix flake check`, the host build and any GPU run (no KVM or GPU in the review sandbox).
- The estimate above is not a measurement at 96K. The first start after deploy is the test.

## Rollout and checks after deploy

1. Merge. Hosts upgrade overnight; the restart reloads the model and clients see errors until it is ready.
2. `journalctl -u inkling-inference -b` should show `n_ctx = 98304` (or `n_ctx_seq`) and no `out of memory`.
3. `nvidia-smi` after a long prompt: both GPUs should keep at least 2 GiB free. Send the log lines with
   `KV buffer size` and `compute buffer size` so the next step (higher context or more slots) can use measured
   numbers instead of this estimate.
