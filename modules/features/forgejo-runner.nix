# Forgejo Actions runner for the GitHub mirror, on the same host as Forgejo.
#
# It gives the mirror (aljam/nixlab) a CI that runs on local hardware. Only
# .forgejo/workflows/ci.yml is used: when a repository has a .forgejo/workflows
# directory Forgejo ignores .github/workflows, so the GitHub security workflows
# never run here.
#
# - One runner, one job at a time, label "nixos:host": jobs run directly on the
#   host as the unprivileged user forgejo-runner, with the Nix daemon for
#   builds. No containers and no Podman. The user is in the "users" group
#   because nix.settings.allowed-users is "@users".
# - It opens no listening port: it polls Forgejo, and the act cache server is
#   turned off.
# - Registration uses Forgejo's shared-secret method. The 40-character secret in
#   secrets/forgejo.yaml is registered by forgejo-bootstrap.service
#   (forgejo-bootstrap.sh, with --secret-stdin so it never appears in argv),
#   and the runner reads it as a systemd credential. The first 16 characters
#   of the secret are the runner's identifier, so they are fixed here and the
#   runner's UUID is the hex of those 16 characters (the register command
#   prints the same UUID and the script fails if it differs).
# - The runner is registered for the mirror repository only.
{
  lib,
  config,
  pkgs,
  mkSecret,
  ...
}:
let
  cfg = config.modules.features.forgejo-runner;
  fcfg = config.services.forgejo;
  server = fcfg.settings.server;

  instance = config.networking.hostName;
  unit = "forgejo-runner-${instance}";

  secretName = "forgejo-runner-secret";
  secretPath = config.sops.secrets.${secretName}.path;

  # Secrets must start with "a3f1c90e5b7d2468" (see docs/runbooks/forgejo.md).
  # The UUID is the hex encoding of those 16 characters.
  uuid = "61336631-6339-3065-3562-376432343638";
in
{
  options.modules.features.forgejo-runner.enable =
    lib.mkEnableOption "a Forgejo Actions runner for the mirror repository, on this host";

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = config.modules.features.forgejo.enable;
        message = "modules.features.forgejo-runner needs modules.features.forgejo on the same host.";
      }
    ];

    sops.secrets.${secretName} = mkSecret {
      name = secretName;
      sopsFile = ../../secrets/forgejo.yaml;
      owner = fcfg.user;
      group = fcfg.group;
      restartUnits = [
        "forgejo-bootstrap.service"
        "${unit}.service"
      ];
    };

    services.forgejo.settings.actions.ENABLED = true;

    # Registration happens in forgejo-bootstrap (it has the Forgejo database
    # access and runs after the mirror exists), triggered by this credential.
    systemd.services.forgejo-bootstrap = {
      environment = {
        RUNNER_NAME = instance;
        RUNNER_UUID = uuid;
      };
      serviceConfig.LoadCredential = [ "runner-secret:${secretPath}" ];
    };

    users.groups.forgejo-runner = { };
    users.users.forgejo-runner = {
      isSystemUser = true;
      group = "forgejo-runner";
      extraGroups = [ "users" ];
      home = "/var/lib/forgejo-runner/${instance}";
    };

    services.forgejo-runner.instances.${instance} = {
      enable = true;

      # Replaces the module's default list (which has nodejs and wget for
      # JavaScript actions; ci.yml uses none). gitMinimal is always added.
      hostPackages = with pkgs; [
        bash
        coreutils
        curl
        findutils
        gawk
        gnugrep
        gnused
        jq
        config.nix.package
      ];

      settings = {
        runner = {
          capacity = 1;
          timeout = "1h";
          labels = [ "nixos:host" ];
        };
        # The act cache server would listen on a LAN port.
        cache.enabled = false;
        server.connections.default = {
          url = "http://${server.HTTP_ADDR}:${toString server.HTTP_PORT}";
          inherit uuid;
        };
      };

      secrets.server.connections.default.token_url = secretPath;
    };

    roles.security.systemdHardenedServices = [ unit ];

    systemd.services.${unit} = {
      # The runner can only declare itself once bootstrap has registered it.
      after = [ "forgejo-bootstrap.service" ];
      requires = [ "forgejo-bootstrap.service" ];

      serviceConfig = {
        # A dynamic user cannot be in the "users" group, which the Nix daemon
        # requires (nix.settings.allowed-users).
        DynamicUser = lib.mkForce false;
        User = "forgejo-runner";
        Group = "forgejo-runner";
        StateDirectoryMode = "0700";

        # Jobs run arbitrary commands from the repository: cap what they can use.
        MemoryMax = "8G";
        CPUQuota = "400%";
        TasksMax = 2048;

        # Jobs may reach the internet (flake inputs) but not the LAN or the
        # tailnet: only Forgejo on this host and the DNS resolver.
        IPAddressAllow = [
          "localhost"
          server.HTTP_ADDR
        ]
        ++ config.networking.nameservers;
        IPAddressDeny = [
          "10.0.0.0/8"
          "172.16.0.0/12"
          "192.168.0.0/16"
          "100.64.0.0/10"
          "169.254.0.0/16"
          "fc00::/7"
          "fe80::/10"
        ];

        # Nix reads /proc/meminfo and friends; the hardening baseline hides them.
        ProcSubset = "all";
        CapabilityBoundingSet = [ "" ];
        RestrictNamespaces = true;
        RestrictAddressFamilies = [
          "AF_UNIX"
          "AF_INET"
          "AF_INET6"
        ];
        SystemCallArchitectures = "native";
      };
    };
  };
}
