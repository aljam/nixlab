# modules/roles/server-core.nix
# Core server configuration: networking, monitoring, and essential services
# Applied to: r730, r730xd, and other servers
{
  config,
  lib,
  pkgs,
  ...
}:

let
  # Use proxy IP from fleet config as gateway.
  # This must be explicit: a silent fallback can hide topology drift.
  gateway = config.networking.fleet.proxy.ip;
in
{
  imports = [
    ../features/host-baseline.nix
    ../features/node-exporter.nix
    ../features/reverse-proxy-backends.nix
    ../features/libvirt.nix
    ../features/kanidm-unix.nix
  ];

  assertions = [
    {
      assertion = config.networking.fleet.proxy.ip != null;
      message = "server-core requires networking.fleet.proxy.ip to be configured.";
    }
  ];

  # Every host importing this role is a server; this drives the
  # server-vs-gaming exclusivity assertion in modules/features/security-policy.nix.
  roles.server.enable = true;

  # Publish host security-baseline metrics through node-exporter's textfile
  # collector; Prometheus only scrapes servers, so desktops do not need it.
  modules.features.host-baseline.enable = true;

  # Kanidm SSH and shell login, in addition to local users (docs/runbooks/kanidm-unix.md).
  modules.features.kanidm-unix.enable = true;

  # Servers run libvirt headlessly and are managed from an authorized desktop.
  modules.features.libvirt.remoteManagement.enable = true;
  modules.features.libvirt.adminUsers = [ "aljam" ];

  networking.interfaces.eno1.ipv4.addresses = [
    {
      address = config.networking.fleet.${config.networking.hostName}.ip;
      prefixLength = 24;
    }
  ];

  # Disable NetworkManager on servers (use systemd-networkd)
  networking.networkmanager.enable = false;

  # Disable IPv6
  networking.enableIPv6 = false;

  # Use nftables for firewall
  networking.nftables.enable = true;

  # Conservative kernel hardening for servers only (desktops are left alone
  # for gaming). None of these changes a listening port or a route.
  boot.kernel.sysctl = {
    "kernel.kptr_restrict" = 2;
    "kernel.dmesg_restrict" = 1;
    "kernel.unprivileged_bpf_disabled" = 1;
    "net.core.bpf_jit_harden" = 2;
    "net.ipv4.conf.all.accept_redirects" = 0;
    "net.ipv4.conf.default.accept_redirects" = 0;
    "net.ipv4.conf.all.send_redirects" = 0;
    "net.ipv4.conf.default.send_redirects" = 0;
  };

  # Gateway and DNS from fleet configuration
  networking.defaultGateway = gateway;
  networking.nameservers = [ gateway ];

  # Backend servers are reached through the pfSense HAProxy gateway.
  # Do not allow direct HTTP/HTTPS ingress here.

  # Container runtime
  virtualisation.podman = {
    enable = true;
    dockerCompat = false;
    dockerSocket.enable = false;
  };

  # System packages for servers
  environment.systemPackages = [
    pkgs.lsof
    pkgs.tcpdump
    pkgs.wireguard-tools
    pkgs.mkcert
  ];
}
