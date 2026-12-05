# Public endpoint

## Applies to

`PublicEndpointDown`, `PublicCertificateExpiringSoon`, `PublicCertificateExpiringCritical`.

## Check

Public traffic reaches the servers through the pfSense HAProxy gateway, which is outside this repository ([KG-34](../KNOWN-GAPS.md#kg-34-gateway-configuration-is-outside-the-repository)). Work from the outside in:

1. Resolve the name from outside and inside the network.
2. Check the TLS certificate and chain served by the endpoint.
3. Check HAProxy backend status on pfSense.
4. Check the backend service on its server: `systemctl status <unit>` and the service's own health URL.

## Respond

- DNS wrong or missing: fix at the gateway.
- Certificate expired or near expiry: renew in pfSense and verify HAProxy serves the new one.
- Backend marked down: fix the service. Servers should not accept direct HTTP or HTTPS, so test through the gateway.
- Backend up but endpoint down: check the HAProxy backend address against `networking.fleet.<host>.ip`; a mismatch is a repository PR, not a live edit.

For a specific service, continue with the [Public service recovery matrix](public-service-recovery-matrix.md).

## Verify

The endpoint returns the expected response from outside the network, the certificate is valid with a full chain, and the alert clears.

## Related

- [Upstream network](upstream-network.md)
- [Alert runbook map](alert-runbook-map.md)
