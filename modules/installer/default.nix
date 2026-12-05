# Recovery installer image, built with `nix build .#installer-iso`.
#
# The stock NixOS minimal image already ships sshd, git, ZFS, smartmontools,
# nvme-cli and cryptsetup, so this module only adds what the stock image lacks.
# It holds no secrets and no host configuration.
{ modulesPath, pkgs, ... }:

{
  imports = [ "${modulesPath}/installer/cd-dvd/installation-cd-minimal.nix" ];

  networking.hostName = "nixlab-installer";

  # `nix build .#nixosConfigurations.<host>...` needs flakes, which the stock
  # image leaves off.
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  # Recovery-oriented additions that the stock minimal image does not provide.
  # Keep this lean: no desktop environment, secrets, or offensive-security tools.
  environment.systemPackages = with pkgs; [
    # Filesystem and disk recovery
    btrfs-progs
    parted
    gptfdisk
    e2fsprogs
    lvm2
    mdadm

    # Backup and data recovery
    openssh
    restic
    rsync

    # Flake and Git workflow
    gh
    jq

    # Interactive recovery
    tmux
    neovim
    vim

    # System and hardware debugging
    htop
    iotop
    lsof
    strace
    pciutils
    usbutils
    dmidecode
    lshw

    # Boot debugging
    efibootmgr
    efivar

    # Network debugging
    ethtool
    mtr
    tcpdump
    dnsutils
    curl
    wget
  ];
}
