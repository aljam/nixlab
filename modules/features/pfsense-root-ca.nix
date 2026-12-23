{ mkSecret, ... }:
{
  # The repository requires SOPS secrets to be owner-only mode 0400.
  # Matrix Synapse reads this public pfSense root CA to verify PostgreSQL TLS.
  sops.secrets.pfsense-root-ca-matrix = mkSecret {
    name = "pfsense-root-ca-matrix";
    sopsFile = ../../secrets/matrix.yaml;
    key = "pfsense-root-ca";
    owner = "matrix-synapse";
    group = "matrix-synapse";
    restartUnits = [ "matrix-synapse.service" ];
  };
}
