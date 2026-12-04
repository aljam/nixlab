# Code review: OpenCode header timeout for Inkling (2026-12-04)

Revision reviewed: `67163c4` (`main`, "feat(inkling): raise the context window from 96K to 128K tokens (#972)").

Review order follows `AGENTS.md`: security first, then KISS, then DRY. One concern: OpenCode gives up on a request
if the server sends no response headers within 5 minutes, and `llama-server` sends none until the first token of the
answer is ready. A long cold prompt on `r730` can take longer than that. The change adds one setting to the
`inkling-local` provider. `opencode.nix` is a shared user module, so it applies to every desktop host that imports
`home-gui.nix` (`navi` and `oryx`); no server host changes.

## Summary

| ID | Severity | Type | Title | Status |
| --- | --- | --- | --- | --- |
| F1 | INFO | Security | No new exposure: one client-side setting | Verified |
| F2 | MEDIUM | Operations | Cold prompts above about 33K tokens can be aborted by the client | Fixed by `headerTimeout = false` |
| F3 | LOW | KISS and DRY | One setting on one provider | Implemented |
| F4 | LOW | Operations | A stuck server is no longer reported after 5 minutes | Accepted, cancel by hand |

## F1. INFO: Security surface is unchanged

- The setting only changes how long the client waits. The provider URL, the API key handling and the sandbox are
  untouched, and no port is opened.

## F2. MEDIUM: Why requests are aborted

- OpenCode waits 5 minutes by default for response headers
  ([OpenCode config docs](https://dev.opencode.ai/v1/docs/config/)). The timer ends when headers arrive and does not
  limit the streamed answer.
- `llama-server` waits for the first result of a task before it returns the response, so the headers arrive only
  after the prompt has been processed (`tools/server/server-context.cpp` in the pinned tag `b12611`, the
  `first_result` handling).
- Measured on `r730` on 2026-12-04: 25,019 tokens took 210 s, and the rate falls as the prompt grows. A
  straight-line fit gives about 5 minutes at 33K tokens, 25 minutes at 98K and 41 minutes at 128K (see the 128K
  review; likely lower bounds). Anything above about 33K cold tokens hits the 5-minute limit.
- This happens when the prompt cache does not cover the prompt: a new session, a session whose cache was evicted
  by the second slot, or a restart of `inkling-inference`.
- Fix: `headerTimeout = false` in the provider options, which the docs describe as disabling the limit. The
  chunk timeout is left at its default, because once the first token arrives chunks follow about every 0.1 second, and
  by estimate no more than tens of seconds apart while the other slot processes a batch of up to 2,048 prompt
  tokens.

## F3. LOW: KISS and DRY

- One setting and a comment on one provider. No new option, helper or module. `perplexity-agent` keeps the defaults.
- A finite value was considered. 60 minutes would cover the estimate for 128K, but the estimate is a
  lower bound and any finite value brings the same failure back for a larger prompt.

## F4. LOW: What is given up

- A server that accepts the connection and never answers is no longer reported after 5 minutes. Connection
  refused and connection reset errors still appear at once, so a stopped or restarting `r730` is reported
  immediately. Cancel the request by hand if it hangs.

## Validation limits

- The module generates `opencode.json` from the attribute set; `headerTimeout = false` serializes to the JSON value
  `false`. `nixfmt` reports the file as formatted.
- Not run: a home-manager build and OpenCode itself. The setting is documented under `provider.<id>.options` for
  OpenCode v1 and is accepted in the same place by v2 according to
  [an OpenCode issue](https://github.com/anomalyco/opencode/issues/26602). The configuration file uses that shape
  already (`options.baseURL`).

## Rollout and checks after deploy

1. Merge, then rebuild `navi` and `oryx` as usual. Restart OpenCode.
2. `grep headerTimeout ~/.config/opencode/opencode.json` should show `false` under `inkling-local`.
3. Start a new session with a prompt of 40K tokens or more. It should take longer than 5 minutes to begin
   answering without an error. Until the first token arrives, `journalctl -u inkling-inference -f` on `r730` shows
   the prefill progress.
