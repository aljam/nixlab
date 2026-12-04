{
  config,
  lib,
  pkgs,
  ...
}:

let
  # Every host uses the same login and key; only the address differs.
  mkHost = host: hostname: {
    inherit host hostname;
    user = "aljam";
    identityFile = "~/.ssh/id_ed25519";
    identitiesOnly = true;
  };

  hosts = {
    r820 = "192.168.1.4";
    r730 = "192.168.1.3";
    r730xd = "192.168.1.2";
    navi = "navi";
    oryx = "oryx";
    brayd = "2.25.165.52";
  };
in
{
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;

    settings = {
      "*" = {
        addKeysToAgent = true;
      };
    }
    // lib.mapAttrs mkHost hosts;
  };

  systemd.user.services.ssh-agent = {
    Unit = {
      Description = "OpenSSH authentication agent";
      Documentation = [ "man:ssh-agent(1)" ];
    };

    Service = {
      Type = "simple";
      Environment = "SSH_AUTH_SOCK=%t/ssh-agent.socket";
      ExecStart = "${lib.getExe' pkgs.openssh "ssh-agent"} -D -a %t/ssh-agent.socket";
      Restart = "on-failure";
      RestartSec = 5;
    };

    Install.WantedBy = [ "default.target" ];
  };

  home.sessionVariables.SSH_AUTH_SOCK = "\${XDG_RUNTIME_DIR}/ssh-agent.socket";
}
