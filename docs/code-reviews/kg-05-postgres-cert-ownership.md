# KG-05: PostgreSQL TLS certificate ownership

## Finding

`modules/features/postgres.nix` and `scripts/deploy-postgres-cert.sh` both
write `/var/lib/postgresql/tls/server.crt` and `server.key` on `r820`.

The NixOS timer replaced a certificate approaching expiry with a self-signed
certificate. That could silently overwrite a valid pfSense-issued certificate
before the administrator deployed its renewal.

## Change

Make the NixOS `postgresql-tls-cert` unit bootstrap-only:

- If both `server.crt` and `server.key` exist and are non-empty, do nothing.
- Generate a self-signed certificate only when one or both files are missing
  or empty.
- Never replace an existing certificate pair based on expiry.

`scripts/deploy-postgres-cert.sh` remains the sole writer for renewed
pfSense certificates.

## Expiry behavior

An expired deployed certificate remains in place until the administrator runs
the deployment script with the renewed pfSense certificate. Existing
certificate-expiry monitoring provides the warning; PostgreSQL TLS connections
will fail once the certificate expires.

## Risk

Low. The change removes an automatic replacement path and preserves the
existing bootstrap behavior for a fresh host.

## Verification

- `nix flake check`
- Build r820
- Confirm an existing certificate pair is untouched by the timer
- Run the deployment script after the next pfSense renewal
- Confirm the deployed certificate remains in place after the timer runs
