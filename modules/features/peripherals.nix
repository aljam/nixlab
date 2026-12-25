{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.modules.features.peripherals.enable =
    lib.mkEnableOption "desktop peripheral management tools";

  config = lib.mkIf config.modules.features.peripherals.enable {
    # Installs qFlipper and the upstream Flipper Zero udev rules so a
    # logged-in desktop user can reach the device without root.
    hardware.flipperzero.enable = true;

    # hid-parser (solaar dependency) pins flit_core<4 but nixpkgs ships 4.x.
    # Drop this overlay once nixpkgs fixes hid-parser.
    nixpkgs.overlays = [
      (final: prev: {
        pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
          (pyFinal: pyPrev: {
            hid-parser = pyPrev.hid-parser.overridePythonAttrs (old: {
              postPatch = (old.postPatch or "") + ''
                sed -i -E 's/(flit_core *>= *[0-9.]+) *, *<4/\1/; s/flit_core *<4 *, */flit_core/' pyproject.toml
                ! grep -qE 'flit_core.*<4' pyproject.toml
              '';
            });
          })
        ];
      })
    ];

    environment.systemPackages = with pkgs; [
      solaar
    ];
  };
}
