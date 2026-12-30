# SSH access and brute-force protection.
#
# SSH access is key-only and group-based. Members of `wheel` may log in with
# public keys; when the deploy user feature is enabled, members of `deploy`
# may also log in.
#
# Adding a user to `wheel` intentionally grants SSH access and administrative
# privileges.
#
# Password authentication, empty passwords, direct root login, interactive
# keyboard authentication, and X11, TCP, and agent forwarding are disabled.
#
# Port 22 is open only to the sources in
# `networking.sshAllowedSources`: the home LAN (192.168.1.0/24) and the
# Tailscale range (100.64.0.0/10), which is where SSH from navi and oryx
# arrives. On desktops, tailscaled's own ts-input chain also accepts
# everything on tailscale0. Recovery is the console.
#
# Fail2ban constrains repeated key probing, connection abuse, and noisy
# authentication attempts. It is not a password-brute-force control because
# password authentication is disabled.
{
  config,
  lib,
  ...
}:

let
  sshAllowedSources = config.networking.sshAllowedSources;
  sshAllowedSource = lib.concatStringsSep "," sshAllowedSources;
in
{
  options.modules.features.ssh.enable = lib.mkEnableOption "SSH access and brute-force protection";

  config = lib.mkIf config.modules.features.ssh.enable {
    services.openssh = {
      enable = true;
      # Opened below for sshAllowedSource only.
      openFirewall = false;
      settings = {
        PasswordAuthentication = false;
        PermitEmptyPasswords = false;
        PermitRootLogin = "no";
        KbdInteractiveAuthentication = false;
        AllowGroups = [ "wheel" ] ++ lib.optional config.roles.security.deployUser.enable "deploy";
        X11Forwarding = false;
        AllowTcpForwarding = false;
        AllowAgentForwarding = false;
        AllowStreamLocalForwarding = false;
        # Logs the fingerprint of the key used for each login.
        LogLevel = "VERBOSE";
        MaxAuthTries = 3;
        LoginGraceTime = 20;
        MaxSessions = 10;
        MaxStartups = "10:30:60";
        ClientAliveInterval = 300;
        ClientAliveCountMax = 2;

        # These must be set here and not in extraConfig. NixOS writes
        # `settings` (which has its own defaults for all three) before
        # extraConfig, and sshd keeps the first value it reads for a keyword.
        #
        # Curve25519 key exchange, alone or as a post-quantum hybrid.
        KexAlgorithms = [
          "mlkem768x25519-sha256"
          "sntrup761x25519-sha512"
          "sntrup761x25519-sha512@openssh.com"
          "curve25519-sha256"
          "curve25519-sha256@libssh.org"
        ];
        # AEAD ciphers only.
        Ciphers = [
          "chacha20-poly1305@openssh.com"
          "aes256-gcm@openssh.com"
          "aes128-gcm@openssh.com"
        ];
        # Encrypt-then-MAC with SHA-2 only.
        Macs = [
          "hmac-sha2-512-etm@openssh.com"
          "hmac-sha2-256-etm@openssh.com"
        ];
      };
    };

    services.fail2ban = {
      enable = true;
      jails.sshd = {
        enabled = true;
        settings = {
          filter = "sshd";
          port = "ssh";
          logpath = "%(sshd_log)s";

          # SSH password authentication is disabled, so these limits primarily
          # constrain repeated key probing, connection abuse, and noisy
          # authentication attempts rather than password brute force.
          maxretry = 5;
          findtime = "10m";
          bantime = "1h";
        };
      };
    };

    # Servers use nftables. Desktops use iptables, which ignores
    # extraInputRules, so they get the same rule through extraCommands.
    networking.firewall.extraInputRules = lib.mkIf (config.networking.firewall.backend == "nftables") ''
      ip saddr { ${sshAllowedSource} } tcp dport 22 accept comment "SSH from home LAN and Tailscale"
    '';
    networking.firewall.extraCommands = lib.mkIf (config.networking.firewall.backend == "iptables") ''
      ${lib.concatMapStringsSep "\n" (
        s: "iptables -A nixos-fw -p tcp -s ${s} --dport 22 -j nixos-fw-accept"
      ) sshAllowedSources}
    '';

    users.mutableUsers = false;

    assertions = [
      {
        assertion = config.services.openssh.settings.PasswordAuthentication == false;
        message = "SSH password authentication must remain disabled.";
      }
      {
        assertion = config.services.openssh.settings.PermitRootLogin == "no";
        message = "Direct SSH root login must remain disabled.";
      }
      {
        assertion = config.services.openssh.settings.KbdInteractiveAuthentication == false;
        message = "SSH interactive authentication must remain disabled.";
      }
    ];
  };
}
