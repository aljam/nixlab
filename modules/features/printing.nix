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

      # Gutenprint carries the PIXMA MX532 PPD. HPLIP carries the PPDs for
      # HP LaserJet models such as the Color LaserJet 2605dn. cups-bjnp
      # provides the network backend used by Canon PIXMA printers.
      drivers = with pkgs; [
        cups-bjnp
        gutenprint
        hplip
      ];
    };

    # sane-pixma supports the MX530 series over USB and Wi-Fi. Keep
    # sane-airscan as a fallback for driverless eSCL/WSD discovery.
    hardware.sane = {
      enable = true;
      extraBackends = [ pkgs.sane-airscan ];
    };

    environment.systemPackages = with pkgs; [
      simple-scan
    ];
  };
}
