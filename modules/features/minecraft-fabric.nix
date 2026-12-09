{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

let
  cfg = config.modules.features.minecraft-fabric;

  modSymlink = pkgs.linkFarm "minecraft-fabric-mods" (
    map (mod: {
      name = mod.name or (builtins.baseNameOf (toString mod));
      path = mod;
    }) cfg.mods
  );
in
{
  imports = [
    inputs.nix-minecraft.nixosModules.minecraft-servers
  ];

  options.modules.features.minecraft-fabric = {
    enable = lib.mkEnableOption "Fabric modded Minecraft server";

    package = lib.mkOption {
      type = lib.types.package;
      default =
        inputs.nix-minecraft.legacyPackages.${pkgs.stdenv.hostPlatform.system}.fabricServers.fabric;
      defaultText = lib.literalExpression "inputs.nix-minecraft.legacyPackages.\\${pkgs.stdenv.hostPlatform.system}.fabricServers.fabric";
      description = "Fabric server package used by the Minecraft server.";
    };

    dataDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/minecraft";
      description = "Parent state directory for the Fabric server.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 25565;
      description = "TCP and UDP port used by the Fabric server.";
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
      default = "nixlab Fabric server";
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

    mods = lib.mkOption {
      type = lib.types.listOf (lib.types.either lib.types.path lib.types.package);
      default = [ ];
      description = "Fabric mod JARs exposed in the server's mods directory.";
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

      servers.fabric = {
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

        symlinks.mods = modSymlink;
      };
    };
  };
}
