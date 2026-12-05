# Recovery installer image, built with `nix build .#installer-iso`.
#
# The stock NixOS minimal image already ships sshd, git, ZFS, smartmontools,
# nvme-cli and cryptsetup, so this module only adds what the stock image lacks.
# It holds no secrets and no host configuration.
{ modulesPath, ... }:

{
  imports = [ "${modulesPath}/installer/cd-dvd/installation-cd-minimal.nix" ];

  networking.hostName = "nixlab-installer";

  # `nix build .#nixosConfigurations.<host>...` needs flakes, which the stock
  # image leaves off.
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
}
