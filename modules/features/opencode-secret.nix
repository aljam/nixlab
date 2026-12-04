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
    enable = lib.mkEnableOption "Perplexity API key and GitHub MCP token secrets for OpenCode";
  };

  config = lib.mkIf cfg.enable {
    sops.secrets =
      lib.genAttrs
        [
          "perplexity_api_key"
          "github_mcp_token"
          "inkling_api_key"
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
