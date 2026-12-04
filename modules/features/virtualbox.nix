{
  config,
  pkgs,
  lib,
  ...
}:

let
  cachyosKernelPackages = pkgs.cachyosKernels."linuxPackages-cachyos-latest";

  # NixOS's VirtualBox host module calls:
  #   kernelPackages.virtualbox.override { virtualboxHardened = virtualbox; }
  #
  # The CachyOS kernel package already builds its VirtualBox modules against
  # its own kernel, but its override does not accept NixOS's renamed
  # `virtualboxHardened` argument. Add the compatibility wrapper through
  # `extend` so it remains part of the kernel package set after NixOS applies
  # its own extensions.
  kernelPackages = cachyosKernelPackages.extend (
    final: prev: {
      virtualbox = lib.makeOverridable (
        {
          virtualbox ? null,
          virtualboxHardened ? null,
          ...
        }:
        prev.virtualbox
      ) { };
    }
  );
in
{
  options.modules.features.virtualbox.enable = lib.mkEnableOption "VirtualBox desktop virtualization";

  config = lib.mkIf config.modules.features.virtualbox.enable {
    # The desktop role already selects the CachyOS kernel. Replace its package
    # set with the same kernel plus the VirtualBox compatibility wrapper.
    boot.kernelPackages = lib.mkForce kernelPackages;

    virtualisation.virtualbox.host.enable = true;

    # Required to create and manage VMs as the primary desktop user.
    users.users.aljam.extraGroups = [ "vboxusers" ];
  };
}
