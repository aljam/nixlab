{
  config,
  lib,
  ...
}:

{
  options.modules.features.virtualbox.enable = lib.mkEnableOption "VirtualBox desktop virtualization";

  config = lib.mkIf config.modules.features.virtualbox.enable {
    virtualisation.virtualbox.host.enable = true;

    # Required to create and manage VMs as the primary desktop user.
    users.users.aljam.extraGroups = [ "vboxusers" ];
  };
}
