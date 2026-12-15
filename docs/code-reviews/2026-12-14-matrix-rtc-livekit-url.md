# MatrixRTC call regression after lk-jwt-service 0.11.0

## Summary

Outgoing calls stopped after lk-jwt-service was bumped to 0.11.0 and migrated to
application-service mode in `7ef9754`. Synapse, LiveKit and lk-jwt are running,
and the public RTC endpoints answer. The failure is after token exchange: clients
receive a LiveKit URL that does not match the URL advertised by Synapse, so they
cannot open the media connection.

## Evidence

- `modules/features/matrix-rtc.nix` set `LIVEKIT_URL = "wss://rtc.derezzed.info"`.
- `modules/features/matrix-synapse.nix` advertised
  `url = "wss://rtc.derezzed.info/livekit/sfu"`.
- The 0.11.0 deployment guide requires `LIVEKIT_URL` to be the SFU's public URL
  and exactly the same string as `url` in Synapse's `matrix_rtc.transports`.
- The attached Synapse log shows successful `openid/request_token` calls (200)
  and successful federation `openid/userinfo` look-ups from `192.168.1.1` (the
  lk-jwt container), then no successful media connection. The client retries the
  token flow, which is consistent with receiving an unusable SFU URL.

## Findings

### F1. HIGH: `LIVEKIT_URL` does not match the Synapse transport URL

`lk-jwt-service` returns `LIVEKIT_URL` to the client. The value omitted the
`/livekit/sfu` path that HAProxy uses to route to LiveKit. The client therefore
connects to the root of `rtc.derezzed.info` instead of the SFU endpoint.

Fix: derive one `rtcUrl` value in each module and use
`wss://rtc.derezzed.info/livekit/sfu` for both `LIVEKIT_URL` and the Synapse
transport. Add an assertion so the two cannot drift again.

### F2. MEDIUM: Synapse advertises the deprecated `livekit` transport type

Synapse now advertises stable MatrixRTC transport discovery at
`/_matrix/client/v1/rtc/transports`. Clients implementing MSC4195 expect
`type: m.livekit`; `type: livekit` is the deprecated unstable form. Element X
26.12 and Element 1.12.33 use the stable endpoint.

Fix: advertise `type = "m.livekit"` in `matrix_rtc.transports`. The well-known
`rtc_foci` entry keeps `type = "livekit"` because that is the MSC4143 focus
format.

### F3. LOW: secret `restartUnits` names do not match the Podman units

`livekit-jwt-env` lists `livekit.service` and `lk-jwt-service.service`, but
`virtualisation.oci-containers` creates `podman-livekit.service` and
`podman-lk-jwt-service.service`. A secret rotation may not restart the
containers. This is pre-existing and is not changed here to keep the fix small.

## Security review

- No secret values are added to the repository or the derivation.
- The application-service tokens remain in SOPS and are rendered with mode
  `0400` to the Synapse and root owners.
- The change does not widen firewall exposure or publish new ports.
- The assertion compares only public URLs, not tokens.

## Test plan

1. `nix build .#nixosConfigurations.r730xd.config.system.build.toplevel --no-link`.
2. Deploy to `r730xd` and confirm `podman-livekit` and
   `podman-lk-jwt-service` are active.
3. With a valid access token, check `/_matrix/client/v1/rtc/transports` and
   confirm the URL is `wss://rtc.derezzed.info/livekit/sfu` and the type is
   `m.livekit`.
4. Place a call between two accounts and confirm LiveKit logs a participant
   connection rather than only the lk-jwt token exchange.
5. Confirm the existing `livekit-test-token` helper still creates a token.
