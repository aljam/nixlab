{
  config,
  lib,
  inputs,
  ...
}:
{
  imports = [ inputs.maunium-stickerpicker-nix.nixosModules.default ];

  config = {
    services.maunium-stickerpicker = {
      enable = true;

      instances.default = {
        realMatrixDomain = "matrix.derezzed.info";
        stickerMatrixDomain = "stickers.derezzed.info";
      };
    };
  };
}
