# Syncthing for LAN and Tailscale peers.
#
# Global discovery, relays, and NAT traversal stay off. Local discovery stays
# on. Pair devices with static addresses; see docs/syncthing.md.
#
# The GUI listens on loopback only. Sync port 22000 (TCP and UDP) and local
# discovery 21027/udp accept the same sources as SSH. openDefaultPorts stays
# false so those ports are not opened to every source.
#
# Desktops use iptables, which ignores extraInputRules, so they get the same
# rules through extraCommands. Servers use nftables extraInputRules.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.features.syncthing;
  sync = config.services.syncthing;
  declaredFolderPaths = lib.mapAttrsToList (_: folder: folder.path) sync.settings.folders;
  writablePaths = lib.unique (
    [
      cfg.dataDir
      sync.configDir
      sync.databaseDir
    ]
    ++ lib.optional (cfg.obsidianVault != null) cfg.obsidianVault
    ++ declaredFolderPaths
  );
  # ProtectHome=yes makes /home inaccessible. systemd cannot bind a path
  # back underneath it, so ReadWritePaths does not restore /home/aljam.
  homePath = path: path == "/home" || lib.hasPrefix "/home/" path;
  allowedSources = config.networking.sshAllowedSources;
  allowedSource = lib.concatStringsSep "," allowedSources;
  nft = config.networking.firewall.backend == "nftables";
  iptables = config.networking.firewall.backend == "iptables";
  # .stignore is local to each device. Skip Obsidian UI state so open tabs
  # do not fight across navi, oryx, and the hub.
  obsidianStignore = pkgs.writeText "obsidian-syncthing.stignore" ''
    .obsidian/workspace.json
    .obsidian/workspace-mobile.json
    .obsidian/workspace.json.bak
    .obsidian/workspace-mobile.json.bak
    .trash
  '';
in
{
  options.modules.features.syncthing = {
    enable = lib.mkEnableOption "Syncthing file synchronization";

    user = lib.mkOption {
      type = lib.types.str;
      default = "syncthing";
      description = "User the Syncthing system service runs as.";
    };

    group = lib.mkOption {
      type = lib.types.str;
      default = "syncthing";
      description = "Group the Syncthing system service runs as.";
    };

    dataDir = lib.mkOption {
      type = lib.types.path;
      default = "/var/lib/syncthing";
      description = "Syncthing home directory. Shared folders usually live under this path.";
    };

    configDir = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Syncthing configuration and key directory. Null uses the NixOS default under dataDir.";
    };

    overrideDevices = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether Nix deletes devices that are not declared in
        services.syncthing.settings.devices. Leave false until device IDs
        are recorded, so GUI pairing survives a rebuild.
      '';
    };

    overrideFolders = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether Nix deletes folders that are not declared in
        services.syncthing.settings.folders. Leave false until folders are
        declared, so GUI folder setup survives a rebuild.
      '';
    };

    obsidianVault = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        Directory for the shared Obsidian vault. Null skips vault setup.
        Pairing stays in the GUI: this option only creates the directory
        and a local .stignore. Desktops use a path under the user home;
        the r730xd hub uses a folder under dataDir.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    services.syncthing = {
      enable = true;
      inherit (cfg)
        user
        group
        dataDir
        overrideDevices
        overrideFolders
        ;
      guiAddress = "127.0.0.1:8384";
      openDefaultPorts = false;
      settings.options = {
        localAnnounceEnabled = true;
        globalAnnounceEnabled = false;
        relaysEnabled = false;
        natEnabled = false;
      };
    }
    // lib.optionalAttrs (cfg.configDir != null) {
      inherit (cfg) configDir;
    };

    systemd.tmpfiles.rules =
      lib.optionals (cfg.user == "syncthing") [
        "d ${cfg.dataDir} 0700 ${cfg.user} ${cfg.group} -"
      ]
      ++ lib.optionals (cfg.obsidianVault != null) (
        lib.optional (
          cfg.user != "syncthing"
        ) "d ${dirOf cfg.obsidianVault} 0755 ${cfg.user} ${cfg.group} -"
        ++ [
          "d ${cfg.obsidianVault} 0700 ${cfg.user} ${cfg.group} -"
          "L+ ${cfg.obsidianVault}/.stignore - - - - ${obsidianStignore}"
        ]
      );

    systemd.services.syncthing.unitConfig.RequiresMountsFor = [
      cfg.dataDir
    ]
    ++ lib.optional (cfg.obsidianVault != null) cfg.obsidianVault;

    # Shared sandbox baseline. ProtectSystem=strict makes the filesystem
    # read-only, so every declared data, config, and folder path stays writable.
    # GUI-only folders outside those paths will fail until they are declared.
    # Desktop data lives in /home/aljam, which ProtectHome=yes hides.
    roles.security.systemdHardenedServices = [ "syncthing" ];
    systemd.services.syncthing.serviceConfig = {
      ReadWritePaths = writablePaths;
      ProtectHome = lib.mkForce (!(lib.any homePath writablePaths));
    };

    networking.firewall.extraInputRules = lib.mkIf nft ''
      ip saddr { ${allowedSource} } tcp dport 22000 accept comment "Syncthing from home LAN and Tailscale"
      ip saddr { ${allowedSource} } udp dport 22000 accept comment "Syncthing QUIC from home LAN and Tailscale"
      ip saddr { ${allowedSource} } udp dport 21027 accept comment "Syncthing local discovery from home LAN and Tailscale"
    '';

    networking.firewall.extraCommands = lib.mkIf iptables ''
      ${lib.concatMapStringsSep "\n" (s: ''
        iptables -A nixos-fw -p tcp -s ${s} --dport 22000 -j nixos-fw-accept
        iptables -A nixos-fw -p udp -s ${s} --dport 22000 -j nixos-fw-accept
        iptables -A nixos-fw -p udp -s ${s} --dport 21027 -j nixos-fw-accept
      '') allowedSources}
    '';

    assertions = [
      {
        assertion = !(lib.elem 8384 config.networking.firewall.allowedTCPPorts);
        message = "Syncthing GUI port 8384 must stay off allowedTCPPorts; the GUI listens on loopback.";
      }
      {
        assertion = !(lib.elem 22000 config.networking.firewall.allowedTCPPorts);
        message = "Syncthing port 22000 must not be opened through allowedTCPPorts.";
      }
      {
        assertion = !(lib.elem 22000 config.networking.firewall.allowedUDPPorts);
        message = "Syncthing port 22000/udp must not be opened through allowedUDPPorts.";
      }
      {
        assertion = !(lib.elem 21027 config.networking.firewall.allowedUDPPorts);
        message = "Syncthing discovery port 21027/udp must not be opened through allowedUDPPorts.";
      }
    ];
  };
}
