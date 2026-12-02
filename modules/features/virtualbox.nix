{
  config,
  pkgs,
  lib,
  ...
}:

let
  cachyosKernelPackages = pkgs.cachyosKernels."linuxPackages-cachyos-latest";

  # NixOS's VirtualBox host module calls:
  #   kernelPackages.virtualbox.override { inherit virtualbox; }
  #
  # The CachyOS kernel package already builds its VirtualBox modules against
  # its own kernel, but its override does not accept NixOS's `virtualbox`
  # argument. Preserve the CachyOS-built module while accepting that argument.
  kernelPackages = cachyosKernelPackages // {
    virtualbox = lib.makeOverridable (
      {
        virtualbox ? null,
      }:
      cachyosKernelPackages.virtualbox
    ) { };
  };
in
{
  options.modules.features.virtualbox.enable = lib.mkEnableOption "VirtualBox desktop virtualization";

  config = lib.mkIf config.modules.features.virtualbox.enable {
    boot.kernelPackages = kernelPackages;

    virtualisation.virtualbox.host.enable = true;

    # Required to create and manage VMs as the primary desktop user.
    users.users.aljam.extraGroups = [ "vboxusers" ];
  };
}
