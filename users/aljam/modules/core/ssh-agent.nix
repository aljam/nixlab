{
  config,
  lib,
  osConfig,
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

  fleet = osConfig.networking.fleet;

  hosts = {
    r820 = fleet.r820.ip;
    r730 = fleet.r730.ip;
    r730xd = fleet.r730xd.ip;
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
        ControlMaster = "auto";
        ControlPath = "~/.ssh/cm-%C";
        ControlPersist = "10m";
        ServerAliveInterval = 30;
        ServerAliveCountMax = 3;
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
