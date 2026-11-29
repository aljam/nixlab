{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.modules.features.minecraft-paper;

  pluginCopy = lib.concatMapStringsSep "\n" (
    plugin:
    let
      name = plugin.name or (builtins.baseNameOf (toString plugin));
    in
    ''
      install -D -m 0644 "${plugin}" "$pluginsDir/${lib.escapeShellArg name}"
    ''
  ) cfg.plugins;
in
{
  options.modules.features.minecraft-paper = {
    enable = lib.mkEnableOption "Paper Minecraft server";

    package = lib.mkPackageOption pkgs "papermc" { };

    dataDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/minecraft-paper";
      description = "State directory containing the Paper world, configuration, and plugins.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 25565;
      description = "TCP and UDP port used by the Minecraft server.";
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
      default = "4096M";
      description = "JVM maximum heap size.";
    };

    motd = lib.mkOption {
      type = lib.types.str;
      default = "nixlab Paper server";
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

    plugins = lib.mkOption {
      type = lib.types.listOf (lib.types.either lib.types.path lib.types.package);
      default = [ ];
      description = "Paper plugin JARs to install into the server's plugins directory on startup.";
    };
  };

  config = lib.mkIf cfg.enable {
    services.minecraft-server = {
      enable = true;
      declarative = true;
      package = cfg.package;
      dataDir = cfg.dataDir;
      eula = true;
      openFirewall = cfg.openFirewall;
      jvmOpts = "-Xms${cfg.minimumMemory} -Xmx${cfg.maximumMemory}";

      serverProperties = {
        server-port = cfg.port;
        motd = cfg.motd;
        online-mode = true;
        enforce-secure-profile = true;
        white-list = cfg.whitelist != { };
      };

      whitelist = cfg.whitelist;
    };

    systemd.services.minecraft-server = {
      preStart = lib.mkAfter ''
        pluginsDir="${cfg.dataDir}/plugins"
        mkdir -p "$pluginsDir"
        ${pluginCopy}
      '';
    };
  };
}
