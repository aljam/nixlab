# Code review: Qwen4 local inference (2026-12-09)

Revision reviewed: `e768fde` (`main`).

Review order follows `AGENTS.md`: security first, then KISS, then DRY. This adds the
[OBLITERATUS Qwen4-35B-A3B-OBLITERATED](https://huggingface.co/OBLITERATUS/Qwen4-35B-A3B-OBLITERATED)
GGUF to `r730` and exposes it to OpenCode on the desktops.

## Scope

- New `modules/features/qwen-inference.nix`, modelled on `inkling-inference.nix`.
- `hosts/r730/configuration.nix` disables Inkling and enables Qwen4. The two models cannot
  share the two P40s: Inkling already uses about 40.5 GiB across them at 128K context, and
  Qwen4 Q4_K_M is about 35.5 GB before KV cache.
- `users/aljam/modules/core/opencode.nix` adds a `qwen-local` provider on port 8003.

## Security

- The API stays on the LAN and is reachable only from the existing pfSense gateway entry,
  through one `allowedClients` firewall rule. No new public port or proxy route is added.
- The service reuses `/run/secrets/inkling_api_key` instead of introducing a second local
  inference credential. It runs as its own unprivileged user and keeps the shared systemd
  hardening baseline, with only the NVIDIA device exceptions llama.cpp needs.
- The model listens on `8003`, so enabling Qwen4 cannot silently answer requests intended
  for the Inkling endpoint on `8002`.

## KISS

- One new module, one host switch and one provider block. No router, proxy or model-swapping
  daemon is introduced.
- `Conflicts=inkling-inference.service` makes the hardware limit explicit: starting Qwen4
  stops Inkling rather than letting both allocate the same VRAM.
- Qwen4 uses 32K context and two shared slots. That is conservative for a 35.5 GB model on
  48 GB of VRAM and leaves room for compute buffers. Raise `contextLength` only after checking
  `nvidia-smi` on the host.

## DRY

The service boilerplate repeats the Inkling unit because the two models differ in package
source, port, model path and sampling arguments. A shared systemd helper would touch the
working Inkling service for little gain. The package is taken from nixpkgs rather than adding
another pinned llama.cpp flake input; the nixpkgs build is new enough for Qwen4 and is
overridden for CUDA 12.9 and sm_61.

## Risks

- The nixpkgs `llama-cpp` build must still compile for Pascal. The override follows the same
  CUDA 12.9 and `CMAKE_CUDA_ARCHITECTURES=61` pattern as Inkling, but this has not been built
  in the review environment.
- The 32K context is intentionally below the model's native window. A larger value may fit,
  but the exact KV size for this hybrid-attention model is not measured here.
- Downloading the GGUF is manual, as it is for Inkling. The service fails its `ExecStartPre`
  check until the file exists at the configured path.

## Validation

```bash
nix build .#nixosConfigurations.r730.config.system.build.toplevel --no-link
```

On `r730`, place the quant at the configured path, then deploy:

```bash
sudo mkdir -p /var/lib/qwen-inference
sudo hf download OBLITERATUS/Qwen4-35B-A3B-OBLITERATED \
  gguf/Qwen4-35B-A3B-OBLITERATED-Q4_K_M.gguf \
  --local-dir /var/lib/qwen-inference
sudo chown -R qwen-inference:qwen-inference /var/lib/qwen-inference

nix run .#deploy -- r730
systemctl status qwen-inference
journalctl -u qwen-inference -b
nvidia-smi
curl -fsS -m 5 -o /dev/null -w '%{http_code}\n' http://192.168.1.3:8003/health
```

Then select `Qwen4 Local` in OpenCode and send a short prompt before trying a long one.

## Rollback

Set `modules.features.qwenInference.enable = false;` and
`modules.features.inklingInference.enable = true;` in `hosts/r730/configuration.nix`, then
deploy `r730`. The Qwen4 provider can stay in the OpenCode config while its endpoint is down.
