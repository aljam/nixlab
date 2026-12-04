# Code review: Inkling serves more than one prompt at a time (2026-12-04)

Revision reviewed: `42ee087` (`main`, "ci(updates): hosts pull a CI-verified release branch (#954)").

Review order follows `AGENTS.md`: security first, then KISS, then DRY. One concern: `inkling-inference` starts
`llama-server` with `--parallel 1`, so a second request waits until the first one has finished, even when the
two come from different desktops. The request is to work on several prompts at once. The change touches one
host (`r730`).

## Summary

| ID | Severity | Type | Title | Status |
| --- | --- | --- | --- | --- |
| F1 | INFO | Security | No new exposure: same unit, same port, same sandbox | Verified |
| F2 | MEDIUM | Correctness | `--parallel N` alone splits the context into N small windows | Fixed with `--kv-unified` |
| F3 | MEDIUM | Operations | Concurrent prompts share one KV pool and can exhaust it | Documented, one option to undo |
| F4 | LOW | KISS | One option replaces a hidden entry in `extraArgs` | Implemented |
| F5 | LOW | Operations | Untested on the host | Owner validation after deploy |

## F1. INFO: Security surface is unchanged

- The change only edits `llama-server` arguments. It opens no port, adds no capability and changes no secret.
- Every request still needs the API key and still comes from an address in `allowedClients`. More slots do not
  add a listener; they only let the existing listener work on more requests at once.

## F2. MEDIUM: `--parallel` needs `--kv-unified`

- Evidence (llama.cpp tag `b12611`, `tools/server/server.cpp`): the server's automatic mode
  (`--parallel` unset) picks 4 slots and turns on the unified KV cache. An explicit `--parallel N` leaves it
  off, and `--ctx-size` is then divided between the slots. With the current 57,344-token context, two slots
  would get 28,672 tokens each, and a long OpenCode prompt that fits today would fail.
- Fix: pass `--kv-unified`. All slots draw from one pool of `contextLength` tokens, so a single long prompt
  can still use the whole pool while the other slot is idle. The pool is the same size as before, so the main
  KV memory is unchanged. The sliding-window part of the cache may grow with the slot count; Inkling 2 Mini
  uses full attention in 4 of 24 layers and a 1,024-token window in the rest, so any growth should be small.
  This was not measured. Check `nvidia-smi` after deploy.
- With a unified pool and the default `--cache-ram` (8192 MiB, `--cache-idle-slots` on), the server copies an
  idle slot's prompt into system RAM and clears it from VRAM when a new request needs room. A client that
  returns to an earlier conversation can then restore it instead of reprocessing the whole prompt. This is
  upstream default behaviour and needs no extra flag.

## F3. MEDIUM: What concurrency costs

- Two prompts in flight share the GPUs and, with `cpuMoeLayers` above 0, the CPU. Each request is slower than
  it would be alone, but total throughput is higher than when one waits for the other.
- The prompts being processed must fit in 57,344 tokens together. If they do not, `llama-server` retries with
  smaller batches, tries to clear idle slots, and then fails the request with `Context size has been
  exceeded`. Two OpenCode sessions of about 25,000 tokens fit; three or two very long ones do not.
- The default is 2 slots, not the upstream automatic 4: with this pool a larger number would admit more
  prompts than the pool can hold. More slots make sense only after `contextLength` grows.
- Undo: set `modules.features.inklingInference.parallelSlots = 1;` (queueing as before) or revert the PR.

## F4. LOW: KISS and DRY

- One typed option (`ints.positive`, default 2) replaces the hidden `--parallel 1` in `extraArgs`; `extraArgs`
  now defaults to an empty list and stays available for other flags. No new module or abstraction, one host.

## F5. LOW: Validation limits

- Evaluated the module with the pinned `nixpkgs` `lib`: the start script contains `--parallel 2 --kv-unified`
  by default, `--parallel 1 --kv-unified` for `parallelSlots = 1`, and the evaluation rejects `0`.
- `nixfmt` 1.5.0 reports the file as formatted.
- Both flags exist in the pinned tag (`-np, --parallel N`, `-kvu, --kv-unified`).
- Not run: `nix flake check`, the host build, and any GPU run (no KVM and no GPU in the review sandbox).

## Rollout and checks after deploy

1. Merge. The release branch promotes after CI and hosts upgrade overnight; a restart of `inkling-inference`
   reloads the model (start timeout 15 minutes) and clients see errors meanwhile.
2. `journalctl -u inkling-inference -b` should log `n_slots = 2` and `kv_unified = 'true'`.
3. Send two requests from two clients at once; both should stream without the second waiting for the first.
4. Send one long prompt (for example 40,000 tokens) alone; it should still succeed.
