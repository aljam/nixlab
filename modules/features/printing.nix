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
    # scanning. Keep the firewall closed; CUPS stays localhost-only.
    services.avahi = {
      enable = true;
      nssmdns4 = true;
    };

    environment.systemPackages = with pkgs; [
      simple-scan
    ];
  };
}
