# Secure Boot with Lanzaboote.
#
# Replaces GRUB (enabled for every host by `boot.nix`) with signed unified
# kernel images that the firmware verifies against keys you enrol yourself.
# Imported by `roles/desktop-node.nix`, off until a host sets
# `modules.features.secureBoot.enable`. Procedure and recovery:
# docs/runbooks/secure-boot.md.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

let
  cfg = config.modules.features.secureBoot;
in
{
  imports = [ inputs.lanzaboote.nixosModules.lanzaboote ];

  options.modules.features.secureBoot.enable = lib.mkEnableOption ''
    Secure Boot through Lanzaboote. Run `sbctl create-keys` on the host before
    the first rebuild, or the bootloader install fails
  '';

  config = lib.mkIf cfg.enable {
    # Lanzaboote installs the bootloader itself and cannot share the job with
    # GRUB or systemd-boot.
    boot.loader.grub.enable = lib.mkForce false;
    boot.loader.systemd-boot.enable = lib.mkForce false;

    boot.lanzaboote = {
      enable = true;
      # Keys are created on the host with `sbctl create-keys`. They stay out of
      # the repository and the Nix store; this path is outside both.
      pkiBundle = "/var/lib/sbctl";
      # Same limit as GRUB in `boot.nix`. Every entry costs space on the ESP.
      configurationLimit = 10;
    };

    # `sbctl status`, `sbctl verify` and `sbctl enroll-keys`.
    environment.systemPackages = [ pkgs.sbctl ];

    # Installing another host's configuration rewrites the ESP and firmware boot
    # entry, and the firmware then rejects it. Stop before the bootloader install.
    # Installer or chroot recovery: `touch /run/nixlab-skip-host-check` first.
    # nixos-rebuild runs this under systemd-run with no PATH, so use shell
    # builtins only (no `cat`).
    system.preSwitchChecks.hostname = ''
      read -r running < /proc/sys/kernel/hostname
      if [ ! -e /run/nixlab-skip-host-check ] \
        && [ "$running" != "${config.networking.hostName}" ]; then
        echo "Refusing: this configuration is for '${config.networking.hostName}', not '$running'." >&2
        exit 1
      fi
    '';
  };
}
