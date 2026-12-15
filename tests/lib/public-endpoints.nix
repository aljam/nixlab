# Checks on docs/public-endpoints.json shared by public-endpoint-inventory.nix
# and public-service-recovery-drill.nix (one implementation, two check names).
# Returns { failures }, a list of messages; empty when the inventory is valid.
{ lib }:

let
  inventory = builtins.fromJSON (builtins.readFile ../../docs/public-endpoints.json);
  endpoints = inventory.endpoints or [ ];

  positiveStatus =
    status:
    if lib.isList status then
      status != [ ] && lib.all (item: lib.isInt item && item > 0) status
    else
      lib.isInt status && status > 0;

  endpointFailures = lib.concatMap (
    endpoint:
    let
      name = endpoint.name or null;
      url = endpoint.url or null;
      expectedStatus = endpoint.expected_status or null;
      requireHsts = endpoint.require_hsts or null;
      minTlsVersion = endpoint.min_tls_version or null;

      https = url != null && lib.hasPrefix "https://" url;
      statusValid = positiveStatus expectedStatus;
      hstsRequired = requireHsts == true;
      tlsVersionSupported =
        minTlsVersion != null
        && lib.elem minTlsVersion [
          "1.2"
          "1.3"
        ];
    in
    lib.optionals (name == null || name == "") [
      "Public endpoint must declare a non-empty name: ${builtins.toJSON endpoint}"
    ]
    ++ lib.optionals (url == null || url == "") [
      "Public endpoint ${toString name} must declare a URL"
    ]
    ++ lib.optionals (!https) [
      "Public endpoint ${toString name} must use HTTPS: ${toString url}"
    ]
    ++ lib.optionals (!statusValid) [
      "Public endpoint ${toString name} must declare a positive expected_status or a non-empty list of positive expected statuses"
    ]
    ++ lib.optionals (!hstsRequired) [
      "Public endpoint ${toString name} must require HSTS"
    ]
    ++ lib.optionals (!tlsVersionSupported) [
      "Public endpoint ${toString name} must require TLS 1.2 or newer; got ${toString minTlsVersion}"
    ]
  ) endpoints;

  endpointNames = map (endpoint: endpoint.name or "") endpoints;

  duplicateNames = lib.unique (
    lib.filter (name: lib.count (other: other == name) endpointNames > 1) endpointNames
  );

  failures =
    lib.optionals (endpoints == [ ]) [ "Public endpoint inventory must contain at least one endpoint" ]
    ++ map (name: "Public endpoint name is duplicated: ${name}") duplicateNames
    ++ endpointFailures;
in
{
  inherit failures;
}
