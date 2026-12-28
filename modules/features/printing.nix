{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.modules.features.printing.enable = lib.mkEnableOption "CUPS printing and SANE scanning";

  config = lib.mkIf config.modules.features.printing.enable {
    # CUPS listens on localhost only by default. Do not add
    # `listenAddresses` unless remote clients are intentional.
    services.printing = {
      enable = true;

      # HPLIP provides the HP PPDs and backend. The M234dw also supports
      # driverless IPP printing, which is preferred when adding the queue.
      drivers = with pkgs; [
        hplip
      ];
    };

    # sane-airscan handles the M234dw's wireless eSCL/AirScan scanning.
    # Disable the Canon pixma backend so the old MX532 is not discovered.
    hardware.sane = {
      enable = true;
      extraBackends = [ pkgs.sane-airscan ];
      disabledDefaultBackends = [ "pixma" ];
    };

    # Avahi provides mDNS discovery for driverless printing and eSCL
    # scanning. CUPS stays localhost-only. nixpkgs opens UDP 5353 to every
    # source by default; accept it only from the same desktop sources as
    # KDE Connect.
    services.avahi = {
      enable = true;
      nssmdns4 = true;
      openFirewall = false;
    };
    networking.firewall.extraCommands =
      let
        sources = config.networking.sshAllowedSources ++ [ "${config.networking.subnets.nas}.0/24" ];
      in
      lib.concatMapStringsSep "\n" (
        s: "iptables -A nixos-fw -p udp -s ${s} --dport 5353 -j nixos-fw-accept"
      ) sources;

    environment.systemPackages = with pkgs; [
      simple-scan
    ];
  };
}
