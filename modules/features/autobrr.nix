{
  config,
  pkgs,
  domains,
  fleet,
  subnets,
  ...
}:
{
  networking.proxyBackendPorts = [ 7474 ];

  users.groups.autobrr = { };
  users.users.autobrr = {
    isSystemUser = true;
    group = "autobrr";
  };

  roles.security.systemdHardenedServices = [ "autobrr" ];

  services.autobrr = {
    enable = true;
    openFirewall = false;
    # Reached only through the Kanidm forward-auth nginx (sso-forward-auth.nix).
    settings.host = "127.0.0.1";
  };

  systemd.services.autobrr.serviceConfig = {
    ReadWritePaths = [ "/var/lib/autobrr" ];
  };

  assertions = [
    # Autobrr should use the host's service address rather than every interface.
    {
      assertion =
        !(config.services.autobrr.enable or false) || config.services.autobrr.settings.host != "0.0.0.0";
      message = "Autobrr must not bind to all interfaces.";
    }
  ];
}
