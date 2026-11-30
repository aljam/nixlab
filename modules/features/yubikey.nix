{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.modules.features.yubikey;
in
{
  options.modules.features.yubikey = {
    enable = lib.mkEnableOption "YubiKey FIDO2/passkey support";
  };

  config = lib.mkIf cfg.enable {
    # FIDO2/WebAuthn udev rules allow browsers to access a connected YubiKey.
    services.udev.packages = [ pkgs.yubikey-personalization ];

    environment.systemPackages = with pkgs; [
      yubikey-manager
      yubico-authenticator
    ];
  };
}
