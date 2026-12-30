# modules/roles/common.nix
# Baseline configuration shared by every machine.
{
  config,
  lib,
  pkgs,
  hostname,
  inputs,
  ...
}:

{
  imports = [
    # Hardware-specific imports are handled by host configurations.
    ../features/boot.nix
    ../features/log-agent.nix
    ../features/networking-options.nix
    ../features/nix-cache.nix
    ../features/nix-gc
    ../features/sops.nix
    ../features/ssh.nix
    ../features/security-policy.nix
    ../features/systemd-hardening.nix
    ../features/audit-logging.nix
    ../features/automatic-updates.nix
    ../features/upgrade-rollback.nix
    ../features/reliability.nix
    ../features/deploy-user.nix

    inputs.sops-nix.nixosModules.sops
    inputs.home-manager.nixosModules.home-manager
  ];

  options.networking.servicesBindAddress = lib.mkOption {
    type = lib.types.str;
    default =
      let
        host = config.networking.hostName;
      in
      if lib.attrByPath [ host "ip" ] null config.networking.fleet != null then
        config.networking.fleet.${host}.ip
      else
        "127.0.0.1";
    description = ''
      Address used by services that must be reachable by the local HAProxy instance.
    '';
  };

  config = {
    system.stateVersion = lib.mkDefault "26.05";
    networking.hostName = hostname;
    networking.domain = config.networking.myDomain;

    nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";

    home-manager = {
      useGlobalPkgs = true;
      useUserPackages = true;
      backupFileExtension = "hm-backup";
      users.aljam = import ../../users/aljam/home.nix;
      extraSpecialArgs = { inherit inputs hostname; };
    };

    roles.security.deployUser.enable = true;

    modules.features.ssh.enable = true;
    modules.features.boot.enable = true;
    modules.features.nix-cache.enable = true;
    modules.features.audit-logging.enable = true;
    modules.features.automatic-updates.enable = true;
    modules.features.systemd-hardening.enable = true;

    # Desktops keep more: see desktop-node.nix.
    modules.features.nix-gc = {
      enable = true;
      schedule = "Sun 03:00";
      retention = {
        generations = lib.mkDefault 4;
        age = lib.mkDefault "14 days";
      };
    };

    roles.security.sopsAllowedRootSecrets = [
      "nas-credentials"
      "livekit-jwt-env"
    ];

    # `aljam_password` configures the interactive user account through
    # `hashedPasswordFile`; it is consumed during activation rather than by a
    # long-running service.
    #
    # `restic-backup-password` is read by scheduled Restic oneshot jobs, whose
    # unit names depend on configured backup jobs. A rotated password takes
    # effect on the next job invocation.
    #
    # `perplexity_api_key`, `github_mcp_token`, and `llama_api_key` are read
    # by user-launched OpenCode CLI and Desktop processes. `urbit_code` is read
    # by the `urbit-mcp-cookie` oneshot, which runs on a timer; they are not
    # owned by long-running system services.
    roles.security.sopsRestartExemptions = [
      "aljam_password"
      "restic-backup-password"
      "perplexity_api_key"
      "github_mcp_token"
      "llama_api_key"
      "urbit_code"
    ];

    # Every host ships its journal to Loki on r730xd.
    services.nixlab.logShipping = {
      enable = lib.mkDefault true;
      lokiUrl = lib.mkDefault "http://${config.networking.fleet.r730xd.ip}:3100/loki/api/v1/push";
    };

    nixpkgs.config.allowUnfree = true;

    time.timeZone = lib.mkDefault "America/Toronto";
    i18n.defaultLocale = lib.mkDefault "en_CA.UTF-8";
    i18n.extraLocaleSettings = {
      LC_ADDRESS = "en_CA.UTF-8";
      LC_IDENTIFICATION = "en_CA.UTF-8";
      LC_NAME = "en_CA.UTF-8";
      LC_NUMERIC = "en_CA.UTF-8";
      LC_PAPER = "en_CA.UTF-8";
      LC_TIME = "en_CA.UTF-8";
      LC_MEASUREMENT = "en_CA.UTF-8";
    };

    nix.settings.experimental-features = [
      "nix-command"
      "flakes"
    ];

    environment.systemPackages = [
      pkgs.git
      pkgs.vim
      pkgs.curl
      pkgs.wget
      pkgs.jq
      pkgs.ripgrep
      pkgs.fd
      pkgs.htop
      pkgs.btop
      pkgs.nix-output-monitor
    ];
  };
}
