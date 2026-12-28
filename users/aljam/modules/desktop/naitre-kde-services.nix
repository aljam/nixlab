{ pkgs, ... }:

{
  # Hyprland starts kdeconnect-indicator in hyprland-kde-services.nix and Plasma
  # starts it itself. naitre has neither, so run it from naitre-session.target.
  # programs.kdeconnect.enable (desktop-node.nix) provides the package and
  # firewall ports; kdeconnectd is D-Bus-activated by the indicator.
  # Polkit prompts come from DMS's built-in agent on the same target; do not
  # start polkit-kde-authentication-agent-1 here.
  systemd.user.services.kdeconnect-indicator = {
    Unit = {
      Description = "KDE Connect indicator";
      PartOf = [ "naitre-session.target" ];
      After = [ "naitre-session.target" ];
    };
    Service = {
      ExecStart = "${pkgs.kdePackages.kdeconnect-kde}/bin/kdeconnect-indicator";
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = [ "naitre-session.target" ];
  };
}
