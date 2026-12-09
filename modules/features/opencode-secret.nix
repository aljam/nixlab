{
  config,
  lib,
  mkSecret,
  ...
}:

let
  cfg = config.modules.features.opencodeSecret;
in
{
  options.modules.features.opencodeSecret = {
    enable = lib.mkEnableOption "Perplexity API key, GitHub MCP token, Inkling API key, and Urbit MCP cookie secrets for OpenCode";
  };

  config = lib.mkIf cfg.enable {
    sops.secrets =
      lib.genAttrs
        [
          "perplexity_api_key"
          "github_mcp_token"
          "inkling_api_key"
          "urbit_mcp_cookie"
        ]
        (
          name:
          mkSecret {
            inherit name;
            sopsFile = ../../secrets/common.yaml;
            owner = config.users.users.aljam.name;
            group = config.users.users.aljam.group;
          }
        );
  };
}
