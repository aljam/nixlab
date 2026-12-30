# NeoForge 1.21.1 Minecraft server

This module runs a NeoForge 1.21.1 Minecraft server using
[`nix-minecraft`](https://github.com/Infinidoge/nix-minecraft). It is imported
by `r730xd` ([r730xd](hosts/r730xd.md)).

## Enabling

```nix
modules.features.minecraft-neoforge = {
  enable = true;
  openFirewall = false;
  maximumMemory = "6144M";
};
```

The server stores its world, configuration, logs, and mod directory under:

```text
/var/lib/minecraft/neoforge
```

The systemd unit is `minecraft-server-neoforge.service`. The module accepts
Mojang's EULA declaratively.

## Mods

The mods directory is writable:

```text
/var/lib/minecraft/neoforge/mods
```

The requested jar `schizophrenia-3.8_test-neoforge-1.21.1` is not on the public
CurseForge or Modrinth listings for project 1223158. Copy that file into the
mods directory, then restart the unit:

```bash
sudo install -o minecraft -g minecraft -m 0640 \
  schizophrenia-3.8_test-neoforge-1.21.1.jar \
  /var/lib/minecraft/neoforge/mods/
sudo systemctl restart minecraft-server-neoforge.service
```

The newest public NeoForge 1.21.1 release of the same mod is
`schizophrenia-neoforge-1.21.1-2.6.jar`. That file is not installed here.
Public builds of the mod list no extra dependency mods beyond NeoForge and
Minecraft.

Clients need Minecraft 1.21.1, a matching NeoForge loader, and the same mod
jar.

## Access

The firewall is closed by default. To expose the server on the LAN, explicitly
enable:

```nix
modules.features.minecraft-neoforge.openFirewall = true;
```

This opens TCP and UDP port `25565` through the `nix-minecraft` module. For a
private server, prefer Tailscale access and leave the host firewall closed.

## Whitelist

The server uses online-mode authentication. To restrict access, provide a
whitelist mapping of player names to offline-mode UUIDs:

```nix
modules.features.minecraft-neoforge.whitelist = {
  alice = "00000000-0000-0000-0000-000000000000";
};
```

An empty whitelist disables the whitelist.

## Backups

`r730xd` includes a nightly Restic job `minecraft-data` for `/var/lib/minecraft`.
Before relying on it, perform and document a restore test.
