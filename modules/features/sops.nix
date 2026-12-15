{ lib, config, ... }:

let
  # Declare every secret consumed by a module through this helper.
  #
  # The helper makes the secret name, SOPS file, owning user and group, and
  # user-activation requirement explicit. It also enforces owner-only mode
  # 0400.
  #
  # Service-specific SOPS options, such as `restartUnits`, may be supplied as
  # additional arguments. The helper preserves them, but callers cannot
  # override the mandatory owner-only mode.
  #
  # The helper does not encrypt, rotate, deploy, or validate secret contents.
  # Root-owned secrets require an explicit entry in
  # roles.security.sopsAllowedRootSecrets.
  mkSecret =
    {
      name,
      sopsFile,
      owner,
      group,
      neededForUsers ? false,
      restartUnits ? [ ],
      ...
    }@args:
    args
    // {
      inherit
        name
        sopsFile
        owner
        group
        neededForUsers
        restartUnits
        ;
      mode = "0400";
    };

  # Several secrets of one service: mkSecrets { owner, group, sopsFile,
  # restartUnits, ... } { name = { per-secret overrides }; }.
  mkSecrets =
    defaults: secrets:
    lib.mapAttrs (name: args: mkSecret ({ inherit name; } // defaults // args)) secrets;

  sopsSecrets = lib.attrValues config.sops.secrets;

  rootOwnedSecrets = lib.filter (secret: secret.owner == "root") sopsSecrets;

  unauthorizedRootOwnedSecrets = lib.filter (
    secret: !lib.elem secret.name config.roles.security.sopsAllowedRootSecrets
  ) rootOwnedSecrets;

  unauthorizedSecretNames = map (secret: secret.name) unauthorizedRootOwnedSecrets;

  undeclaredSecretOwners = lib.filter (
    secret: secret.owner != "root" && !lib.hasAttr secret.owner config.users.users
  ) sopsSecrets;

  undeclaredSecretGroups = lib.filter (
    secret: !lib.hasAttr secret.group config.users.groups
  ) sopsSecrets;

  # Normalize each secret file to its repository-relative location beneath
  # `secrets/`. Secret files are intentionally flat, so the basename is
  # sufficient and avoids depending on the absolute checkout path.
  secretRelativePaths = map (secret: "secrets/${builtins.baseNameOf secret.sopsFile}") sopsSecrets;

  unapprovedSecretFiles = lib.filter (
    relativePath: !(lib.hasAttr relativePath config.roles.security.sopsApprovedFiles)
  ) secretRelativePaths;

  unauthorizedHostSecretFiles = lib.filter (
    relativePath:
    let
      approvedHosts = config.roles.security.sopsApprovedFiles.${relativePath} or [ ];
    in
    !(lib.elem config.networking.hostName approvedHosts)
  ) secretRelativePaths;

  serviceSecretsWithoutRestartUnits = lib.filter (
    secret:
    secret.owner != "root"
    && !(lib.elem secret.name config.roles.security.sopsRestartExemptions)
    && secret.restartUnits == [ ]
  ) sopsSecrets;

  secretsWithoutRestartUnits = map (secret: secret.name) serviceSecretsWithoutRestartUnits;

  # The operator identity, `aljam`, is intentionally excluded: it is not a
  # NixOS host. These mappings must match the age recipients declared for each
  # file in `.sops.yaml`.
  sopsApprovedFiles = {
    "secrets/common.yaml" = [
      "navi"
      "oryx"
      "r730"
      "r730xd"
      "r820"
    ];

    "secrets/nas.yaml" = [
      "navi"
      "oryx"
    ];

    "secrets/matrix.yaml" = [
      "r730xd"
      "r820"
    ];

    "secrets/vaultwarden.yaml" = [
      "r730xd"
      "r820"
    ];

    "secrets/monitoring.yaml" = [
      "r730"
      "r730xd"
      "r820"
    ];

    "secrets/media.yaml" = [ "r730xd" ];

    "secrets/acme.yaml" = [ "r820" ];

    "secrets/radio.yaml" = [ "r730xd" ];

    "secrets/backups.yaml" = [
      "navi"
      "oryx"
      "r730xd"
      "r820"
    ];

    "secrets/peertube.yaml" = [ "r730xd" ];

    "secrets/forgejo.yaml" = [ "r820" ];

    "secrets/kanidm.yaml" = [ "r820" ];

    "secrets/sso.yaml" = [
      "r730xd"
      "r820"
    ];

    "secrets/ups.yaml" = [
      "r730"
      "r730xd"
      "r820"
    ];
  };
in
{
  options.roles.security.sopsAllowedRootSecrets = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    description = ''
      Names of SOPS secrets that are explicitly allowed to be owned by root.
      This is intended for system-level credentials such as mount credentials,
      mail relay configuration, and services that do not yet have a
      dedicated unprivileged identity.
    '';
  };

  options.roles.security.sopsRestartExemptions = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    description = ''
      Names of service-owned SOPS secrets that intentionally do not restart a
      systemd unit when their value changes. Each exemption must be explicit.
    '';
  };

  options.roles.security.sopsApprovedFiles = lib.mkOption {
    type = lib.types.attrsOf (lib.types.listOf lib.types.str);
    description = "Maps each encrypted SOPS file to the NixOS hosts approved to decrypt it. The operator identity is excluded because it is not a host.";
  };

  config._module.args.mkSecret = mkSecret;
  config._module.args.mkSecrets = mkSecrets;

  # SSO client secrets shared by Kanidm (r820) and its clients on r730xd:
  # grafana-oidc-client-secret and oauth2-proxy-client-secret. They move to
  # secrets/sso.yaml; until that file exists they are read from monitoring.yaml.
  config._module.args.ssoSecretsFile =
    let
      # Written as "sopsFile = ...;" so scripts/check-sops-usage.py sees it.
      sso.sopsFile = ../../secrets/sso.yaml;
    in
    if builtins.pathExists sso.sopsFile then sso.sopsFile else ../../secrets/monitoring.yaml;

  config.roles.security.sopsApprovedFiles = sopsApprovedFiles;

  config.assertions = [
    # Preserve the service-scoped SOPS model. A missing `sopsFile` would
    # otherwise depend on a global default, which this repository intentionally
    # does not define.
    {
      assertion = lib.all (secret: secret.sopsFile != null) sopsSecrets;
      message = "Every sops secret must declare an explicit sopsFile.";
    }

    # Make the effective identity of every decrypted secret explicit.
    {
      assertion = lib.all (secret: secret.owner != null) sopsSecrets;
      message = "Every sops secret must declare an explicit owner.";
    }

    # Make the effective group identity explicit. This prevents a secret from
    # inheriting an unintended group or relying on an implicit default.
    {
      assertion = lib.all (secret: secret.group != null) sopsSecrets;
      message = "Every sops secret must declare an explicit group.";
    }

    # Make permissions explicit and restrict every secret to its owning
    # service identity.
    {
      assertion = lib.all (secret: secret.mode == "0400") sopsSecrets;
      message = "SOPS secrets must use owner-only mode 0400.";
    }

    # Root ownership is sometimes necessary for system-level credentials,
    # but it must be explicit and auditable.
    {
      assertion = unauthorizedRootOwnedSecrets == [ ];
      message = ''
        SOPS secrets owned by root must be listed in
        roles.security.sopsAllowedRootSecrets. Unauthorized secrets:
        ${lib.concatStringsSep ", " unauthorizedSecretNames}
      '';
    }

    # Prevent typos or accidental references to undeclared service identities.
    {
      assertion = undeclaredSecretOwners == [ ];
      message =
        "SOPS secret owners must be declared system users. Undeclared owners: "
        + lib.concatStringsSep ", " (map (secret: secret.owner) undeclaredSecretOwners);
    }

    # Prevent typos or accidental references to undeclared service groups.
    {
      assertion = undeclaredSecretGroups == [ ];
      message =
        "SOPS secret groups must be declared system groups. Undeclared groups: "
        + lib.concatStringsSep ", " (map (secret: secret.group) undeclaredSecretGroups);
    }

    # Ensure credential rotation reaches the service consuming the secret.
    # Root-owned secrets may be consumed by activation paths that cannot be
    # restarted and therefore remain governed by the root-secret allowlist.
    {
      assertion = serviceSecretsWithoutRestartUnits == [ ];
      message =
        "Service-owned SOPS secrets must declare restartUnits, or be explicitly "
        + "exempted in roles.security.sopsRestartExemptions. Secrets without "
        + "restart units: "
        + lib.concatStringsSep ", " secretsWithoutRestartUnits;
    }

    # Keep encrypted secrets within the dedicated repository secrets tree.
    {
      assertion = lib.all (
        secret:
        lib.hasInfix "/secrets/" (toString secret.sopsFile)
        && lib.hasSuffix ".yaml" (toString secret.sopsFile)
      ) sopsSecrets;
      message = "Every SOPS secret file must reside beneath secrets/ and use a YAML file.";
    }

    # Every secret file must be explicitly approved in the repository policy.
    {
      assertion = unapprovedSecretFiles == [ ];
      message =
        "SOPS secret files must be listed in roles.security.sopsApprovedFiles: "
        + lib.concatStringsSep ", " unapprovedSecretFiles;
    }

    # Prevent a host from decrypting a secret file intended for another trust
    # boundary.
    {
      assertion = unauthorizedHostSecretFiles == [ ];
      message =
        "This host is not approved to decrypt one or more SOPS secret files: "
        + lib.concatStringsSep ", " unauthorizedHostSecretFiles;
    }
  ];
}
