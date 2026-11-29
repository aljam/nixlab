# Paper Minecraft server

This module runs a Paper Minecraft server through NixOS's built-in
`services.minecraft-server` module. Paper supports server-side plugins, which
are installed declaratively from Nix store paths.

Paper is **not** a Fabric, Forge, or NeoForge mod loader. Use Paper plugins
(`.jar` files) with this module; use a separate Fabric/NeoForge server if you
need client-side or loader-specific mods.

## Enabling

```nix
modules.features.minecraft-paper = {
  enable = true;
  openFirewall = false;
  maximumMemory = "4096M";
};
```

The server stores its world, configuration, logs, and plugins in:

```text
/var/lib/minecraft-paper
```

## Plugin support

Add plugin JARs as Nix paths or derivations:

```nix
modules.features.minecraft-paper.plugins = [
  ./plugins/example-plugin.jar
];
```

The module copies each JAR into `/var/lib/minecraft-paper/plugins` before the
service starts. It does not download plugins at runtime or automatically update
them.

## Access

The firewall is closed by default. To expose the server on the LAN, explicitly
enable:

```nix
modules.features.minecraft-paper.openFirewall = true;
```

This opens TCP and UDP port `25565` using the upstream NixOS Minecraft module.
For a private server, prefer Tailscale access and leave the host firewall
closed.

## Whitelist

The server uses online-mode authentication. To restrict access, provide a
whitelist mapping of player names to offline-mode UUIDs:

```nix
modules.features.minecraft-paper.whitelist = {
  alice = "00000000-0000-0000-0000-000000000000";
};
```

An empty whitelist disables the whitelist.

## Backups

`r730xd` includes a nightly Restic job for `/var/lib/minecraft-paper`. Before
relying on it, perform and document a restore test.
