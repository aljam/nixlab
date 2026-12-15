# Fabric modded Minecraft server

This module runs a Fabric modded Minecraft server using
[`nix-minecraft`](https://github.com/Infinidoge/nix-minecraft). It is separate
from Paper: Fabric runs mods, while Paper runs plugins.
It is imported by `r730xd`, which currently sets `enable = false`
([r730xd](hosts/r730xd.md)).

## Enabling

```nix
modules.features.minecraft-fabric = {
  enable = true;
  openFirewall = false;
  maximumMemory = "6144M";
};
```

The server stores its world, configuration, logs, and mod directory under:

```text
/var/lib/minecraft/fabric
```

## Mod support

Add Fabric mod JARs as Nix paths or derivations:

```nix
modules.features.minecraft-fabric.mods = [
  ./mods/fabric-api.jar
  ./mods/create.jar
];
```

The module creates a read-only `mods` symlink farm, so the deployed mod set is
reproducible. It does not download mods at runtime or automatically update
them.

Most Fabric modpacks require **Fabric API**. Ensure every mod supports the same
Minecraft version and Fabric Loader version.

## Access

The firewall is closed by default. To expose the server on the LAN, explicitly
enable:

```nix
modules.features.minecraft-fabric.openFirewall = true;
```

This opens TCP and UDP port `25565` through the `nix-minecraft` module. For a
private server, prefer Tailscale access and leave the host firewall closed.

## Whitelist

The server uses online-mode authentication. To restrict access, provide a
whitelist mapping of player names to offline-mode UUIDs:

```nix
modules.features.minecraft-fabric.whitelist = {
  alice = "00000000-0000-0000-0000-000000000000";
};
```

An empty whitelist disables the whitelist.

## Backups

`r730xd` includes a nightly Restic job `minecraft-data` for `/var/lib/minecraft-data`. Before
relying on it, perform and document a restore test.
