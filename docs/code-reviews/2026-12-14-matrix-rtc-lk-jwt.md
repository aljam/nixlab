# lk-jwt-service homeserver discovery timeout

## Summary

Element Call reached `lk-jwt-service`, but `POST /sfu/get` hung until HAProxy
returned 504. The container was trying to discover Synapse through the public
`https://matrix.derezzed.info/.well-known/matrix/client` URL from inside the
container, and that request timed out. lk-jwt now resolves Synapse directly on
the host's internal address.

## Evidence

- `podman logs lk-jwt-service` reported:
  `Failed to resolve URL of Client-Server API server_name="matrix.derezzed.info"`
  and `error sending request for url (https://matrix.derezzed.info/.well-known/matrix/client): operation timed out`.
- `POST /sfu/get` with `{}` returned a fast `400 Missing room parameter`, proving
  the service and proxy path were healthy.
- The real request returned `504 Gateway Timeout` at
  `https://rtc.derezzed.info/livekit/jwt/sfu/get`, with the browser reporting a
  CORS error because the 504 response lacked CORS headers.

## Change

- Set `LIVEKIT_CS_API_URL_OVERRIDES="matrix.derezzed.info=http://<hostIp>:8008"`
  so lk-jwt uses Synapse's direct Client-Server API instead of public
  `.well-known` discovery.
- Remove `--add-host=matrix.derezzed.info:<proxy IP>`; it forced the container
  through the public proxy and caused the timeout.

## Security review

- The override uses the host's internal service address, not a new public
  listener.
- No firewall ports are opened or widened.
- Application-service tokens remain in SOPS and are rendered with mode `0400`.

## Test plan

1. Build `.#nixosConfigurations.r730xd.config.system.build.toplevel`.
2. Deploy and restart `podman-lk-jwt-service`.
3. Confirm the log no longer reports `.well-known` discovery failures.
4. Start an Element Call and confirm `/sfu/get` returns 200 with a JWT.
5. Confirm LiveKit logs a participant connection.
