# NeoForge 1.21.1 Minecraft server

This module runs a NeoForge 1.21.1 Minecraft server using
[`nix-minecraft`](https://github.com/Infinidoge/nix-minecraft). It is imported
by `r730xd` ([r730xd](hosts/r730xd.md)).

## Enabling

```nix
modules.features.minecraft-neoforge = {
  enable = true;
  openFirewall = true;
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

`r730xd` sets `openFirewall = true`. The `nix-minecraft` module then opens TCP
port `25565` to any source that can reach the host. UDP `25565` stays closed
unless query is enabled.

The module default remains `openFirewall = false`. Whether pfSense forwards
`25565` from WAN is outside this repository.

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
