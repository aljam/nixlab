{
  config,
  pkgs,
  mkSecret,
  ...
}:

{
  programs.fish.enable = true;

  # extraGroups membership is applied at activation. Declare the group on
  # every host: only r730xd's media stack would otherwise create it.
  users.groups.media = { };

  users.users.aljam = {
    isNormalUser = true;
    shell = pkgs.fish;
    extraGroups = [
      "wheel"
      "media"
    ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHzrMiro1XD8krk5Kb4EWQ+rGjmgKXha/OuOmUZcopRL aljam@navi"
    ];
    hashedPasswordFile = config.sops.secrets.aljam_password.path;
  };

  # Exempt from a restart/reload consumer: the hashed password is consumed by
  # user-account setup rather than a long-running service.
  sops.secrets.aljam_password = mkSecret {
    name = "aljam_password";
    sopsFile = ../../secrets/common.yaml;
    neededForUsers = true;
    owner = "aljam";
    group = "users";
  };
}
