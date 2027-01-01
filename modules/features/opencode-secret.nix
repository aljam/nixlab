{
  config,
  lib,
  pkgs,
  mkSecret,
  ...
}:

let
  cfg = config.modules.features.opencodeSecret;
  user = config.users.users.aljam.name;
  common = {
    sopsFile = ../../secrets/common.yaml;
    owner = user;
    group = config.users.users.aljam.group;
  };
in
{
  options.modules.features.opencodeSecret = {
    enable = lib.mkEnableOption "Perplexity API key, GitHub MCP token, llama-server API key, and Urbit login code secrets for OpenCode, plus a timer that refreshes the Urbit MCP session cookie";
  };

  config = lib.mkIf cfg.enable {
    sops.secrets =
      lib.genAttrs
        [
          "perplexity_api_key"
          "github_mcp_token"
          "llama_api_key"
          "urbit_code"
        ]
        (
          name:
          mkSecret (
            {
              inherit name;
            }
            // common
          )
        );

    # Urbit session cookies expire after 7 days (Max-Age=604800). Log in with
    # the ship's +code and write the fresh cookie value to a runtime file that
    # the opencode wrapper reads at launch.
    systemd.services.urbit-mcp-cookie = {
      description = "Refresh Urbit MCP session cookie";
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      serviceConfig = {
        Type = "oneshot";
        User = user;
        RuntimeDirectory = "urbit-mcp";
        RuntimeDirectoryMode = "0700";
        RuntimeDirectoryPreserve = true;
        UMask = "0077";
      };
      script = ''
        set -eu
        jar=$(mktemp)
        trap 'rm -f "$jar"' EXIT
        # Keep the ship code out of curl argv. `$(< file)` strips trailing
        # newlines the same way the previous command substitution did, and
        # bash `printf` is a builtin so the value never appears in a child
        # process command line. curl reads the form field from stdin.
        code=$(< ${config.sops.secrets.urbit_code.path})
        printf %s "$code" | ${lib.getExe pkgs.curl} -fsS -c "$jar" -o /dev/null \
          https://urbit.${config.networking.myDomain}/~/login -X POST \
          --data-urlencode "password@-"
        unset code
        cookie=$(${lib.getExe pkgs.gawk} '/urbauth/ {print $7}' "$jar")
        [ -n "$cookie" ]
        printf %s "$cookie" > /run/urbit-mcp/cookie.tmp
        mv /run/urbit-mcp/cookie.tmp /run/urbit-mcp/cookie
      '';
    };

    systemd.timers.urbit-mcp-cookie = {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = "1min";
        OnCalendar = "daily";
        Persistent = true;
      };
    };
  };
}
