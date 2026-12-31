# modules/roles/server-core.nix
# Core server configuration: networking, monitoring, and essential services
# Applied to: r730, r730xd, and other servers
{
  config,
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
    ../hardware/dell-poweredge.nix
    ../features/host-baseline.nix
    ../features/node-exporter.nix
    ../features/disk-health.nix
    ../features/reverse-proxy-backends.nix
    ../features/ups.nix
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

  modules.features.node-exporter.enable = true;
  modules.features.reverse-proxy-backends.enable = true;
  modules.features.ups.enable = true;
  modules.features.upgrade-rollback.enable = true;

  # Publish host security-baseline metrics through node-exporter's textfile
  # collector; Prometheus only scrapes servers, so desktops do not need it.
  modules.features.host-baseline.enable = true;

  # SMART and ZFS health metrics. Hosts can override devices or discovery.
  modules.features.disk-health = {
    enable = true;
    autoDiscover = true;
  };

  networking.interfaces.eno1.ipv4.addresses = [
    {
      address = config.networking.fleet.${config.networking.hostName}.ip;
      prefixLength = 24;
    }
  ];

  # Disable NetworkManager on servers. `networking.useNetworkd` is not set,
  # so the scripted network stack stays in effect.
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
    "net.ipv4.conf.all.secure_redirects" = 0;
    "net.ipv4.conf.default.secure_redirects" = 0;
    "net.ipv4.conf.all.accept_source_route" = 0;
    "net.ipv4.tcp_rfc1337" = 1;
    "kernel.yama.ptrace_scope" = 1;
  };

  # Disables hibernation and kexec, so the running kernel cannot be replaced
  # without a reboot. Servers do neither.
  security.protectKernelImage = true;

  # Memory-hardening boot parameters. They take effect at the next reboot;
  # automatic upgrades never reboot.
  boot.kernelParams = [
    "slab_nomerge"
    "randomize_kstack_offset=on"
    "vsyscall=none"
    "debugfs=off"
  ];

  # Network protocols and legacy modules no server uses.
  boot.blacklistedKernelModules = [
    "dccp"
    "sctp"
    "rds"
    "tipc"
    "ax25"
    "netrom"
    "rose"
  ];

  # Only members of the users group may connect to the Nix daemon. Nobody
  # besides root is a trusted user.
  nix.settings.allowed-users = [ "@users" ];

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
