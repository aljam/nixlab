{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

let
  cfg = config.modules.features.minecraft-neoforge;
  serverName = "neoforge";
  serverDir = "${cfg.dataDir}/${serverName}";
in
{
  imports = [
    inputs.nix-minecraft.nixosModules.minecraft-servers
  ];

  options.modules.features.minecraft-neoforge = {
    enable = lib.mkEnableOption "NeoForge 1.21.1 Minecraft server";

    package = lib.mkOption {
      type = lib.types.package;
      default =
        inputs.nix-minecraft.legacyPackages.${pkgs.stdenv.hostPlatform.system}.neoforgeServers.neoforge-1_21_1;
      defaultText = lib.literalExpression "inputs.nix-minecraft.legacyPackages.\\${pkgs.stdenv.hostPlatform.system}.neoforgeServers.neoforge-1_21_1";
      description = "NeoForge 1.21.1 server package used by the Minecraft server.";
    };

    dataDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/minecraft";
      description = "Parent state directory for the NeoForge server.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 25565;
      description = "TCP and UDP port used by the NeoForge server.";
    };

    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Whether to open the configured Minecraft port in the host firewall. Keep disabled unless the server is intentionally LAN-accessible.";
    };

    minimumMemory = lib.mkOption {
      type = lib.types.str;
      default = "2048M";
      description = "JVM initial heap size.";
    };

    maximumMemory = lib.mkOption {
      type = lib.types.str;
      default = "6144M";
      description = "JVM maximum heap size.";
    };

    motd = lib.mkOption {
      type = lib.types.str;
      default = "nixlab NeoForge server";
      description = "Message shown in the Minecraft server list.";
    };

    whitelist = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      example = {
        alice = "00000000-0000-0000-0000-000000000000";
      };
      description = "Mapping of Minecraft usernames to offline-mode UUIDs. Leave empty to disable the whitelist.";
    };
  };

  config = lib.mkIf cfg.enable {
    nixpkgs.overlays = [
      inputs.nix-minecraft.overlay
    ];

    services.minecraft-servers = {
      enable = true;
      eula = true;
      openFirewall = cfg.openFirewall;
      dataDir = cfg.dataDir;

      servers.${serverName} = {
        enable = true;
        autoStart = true;
        package = cfg.package;
        jvmOpts = "-Xms${cfg.minimumMemory} -Xmx${cfg.maximumMemory}";

        serverProperties = {
          server-port = cfg.port;
          motd = cfg.motd;
          online-mode = true;
          enforce-secure-profile = true;
          white-list = cfg.whitelist != { };
        };

        whitelist = cfg.whitelist;

        # Keep mods writable so a jar that is not packaged in Nix can be
        # dropped in. nix-minecraft copies declared files and would delete
        # extra jars on stop.
        extraStartPre = ''
          mkdir -p mods
        '';
      };
    };

    systemd.tmpfiles.rules = [
      "d ${serverDir}/mods 0770 minecraft minecraft - -"
    ];

    roles.security.systemdHardenedServices = [ "minecraft-server-neoforge" ];

    # nix-minecraft already hardens the unit, but it does not set
    # ProtectSystem. The server writes its world under serverDir. The tmux
    # socket lives in RuntimeDirectory=minecraft (/run/minecraft).
    systemd.services."minecraft-server-neoforge".serviceConfig = {
      ReadWritePaths = [ serverDir ];
      # The JVM reads /proc files outside the pid subset.
      ProcSubset = "all";
    };
  };
}
