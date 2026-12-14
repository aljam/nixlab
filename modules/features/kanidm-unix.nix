# Kanidm-backed SSH and shell login on servers (kanidm-unixd).
#
# This only ADDS a way in. Local users, wheel, sudo and authorized_keys files
# are untouched, and so are PasswordAuthentication and the other sshd
# hardening in ssh.nix:
#
# - NSS and PAM ask kanidm-unixd after the local files, and it refuses names
#   that exist locally, so it cannot shadow a local account.
# - SSH keys come from Kanidm through AuthorizedKeysCommand, which is only
#   asked when a user has no matching key in their own authorized_keys.
# - Names are Kanidm SPNs (aljam@auth.<domain>), so they never clash with
#   local names. Only members of the Kanidm group `unix_login` (provisioned
#   in kanidm.nix) may log in; it is also added to sshd's AllowGroups.
# - Kanidm users are not in wheel, so they get no sudo. Grant it by hand
#   (docs/runbooks/kanidm-unix.md).
#
# If Kanidm is down, kanidm-unixd serves from its cache and local logins are
# unaffected. How to use it: docs/runbooks/kanidm-unix.md.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.features.kanidm-unix;
  domain = "auth.${config.networking.myDomain}";
  loginGroup = "unix_login";
in
{
  options.modules.features.kanidm-unix.enable =
    lib.mkEnableOption "Kanidm SSH and shell login (kanidm-unixd)";

  config = lib.mkIf cfg.enable {
    services.kanidm = {
      # r820 runs the server and sets the matching provisioning build itself.
      package = lib.mkDefault pkgs.kanidm_1_12;
      client = {
        enable = true;
        settings.uri = "https://${domain}";
      };
      unix = {
        enable = true;
        sshIntegration = true;
        settings = {
          kanidm.pam_allowed_login_groups = [ loginGroup ];
          default_shell = "/run/current-system/sw/bin/bash";
        };
      };
    };

    # sshd resolves group names through NSS, so it needs the full SPN.
    services.openssh.settings.AllowGroups = [ "${loginGroup}@${domain}" ];
  };
}
