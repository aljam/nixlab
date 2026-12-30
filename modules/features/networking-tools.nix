{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.modules.features.networking-tools.enable =
    lib.mkEnableOption "packet capture and network debugging tools";

  config = lib.mkIf config.modules.features.networking-tools.enable {
    # Configures setcap wrappers to allow packet capture without root
    programs.wireshark = {
      enable = true;
      package = pkgs.wireshark;
    };

    environment.systemPackages = with pkgs; [
      nmap
      tcpdump
      tshark
      mtr
      dnsutils
      whois
      swaks
      iperf3
      ipcalc
      gns3-gui
      gns3-server
      ubridge # Required by GNS3 to bridge simulated networks to physical LANs

      # Firewall, socket, route, and connection-tracking debugging
      nftables
      iproute2
      conntrack-tools
    ];
  };
}
