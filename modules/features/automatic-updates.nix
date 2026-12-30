# Controlled automatic security updates.
#
# Hosts periodically evaluate the fleet flake and switch to a new generation,
# but do not reboot automatically. Hosts follow `main`, whose required CI
# checks—including host builds—gate every change before it is deployed.
{
  config,
  lib,
  ...
}:

{
  options.modules.features.automatic-updates.enable =
    lib.mkEnableOption "nightly flake auto-upgrade without reboot";

  config = lib.mkIf config.modules.features.automatic-updates.enable {
    system.autoUpgrade = {
      enable = true;
      flake = "github:Aljam/nixlab/main";
      dates = "04:00";
      randomizedDelaySec = "30min";
      allowReboot = false;
    };

    assertions = [
      {
        assertion = config.system.autoUpgrade.enable;
        message = "Automatic security updates must remain enabled.";
      }
      {
        assertion = !config.system.autoUpgrade.allowReboot;
        message = "Automatic reboots must remain disabled until explicitly enabled.";
      }
    ];
  };
}
