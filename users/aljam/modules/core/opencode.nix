{
  pkgs,
  lib,
  inputs,
  osConfig,
  ...
}:

let
  r730Ip = osConfig.networking.fleet.r730.ip;
  domain = osConfig.networking.myDomain;
  # Keys are read at launch from root-managed sops files; never enter the Nix store.
  keyFile = "/run/secrets/perplexity_api_key";
  githubKeyFile = "/run/secrets/github_mcp_token";
  llamaKeyFile = "/run/secrets/llama_api_key";
  # Written by the urbit-mcp-cookie timer (modules/features/opencode-secret.nix).
  urbitCookieFile = "/run/urbit-mcp/cookie";

  loadKey = ''
    if [ -z "''${PERPLEXITY_API_KEY:-}" ] && [ -r ${keyFile} ]; then
      PERPLEXITY_API_KEY="$(< ${keyFile})"
      export PERPLEXITY_API_KEY
    fi

    if [ -z "''${GITHUB_PERSONAL_ACCESS_TOKEN:-}" ] && [ -r ${githubKeyFile} ]; then
      GITHUB_PERSONAL_ACCESS_TOKEN="$(< ${githubKeyFile})"
      export GITHUB_PERSONAL_ACCESS_TOKEN
    fi

    if [ -z "''${LLAMA_API_KEY:-}" ] && [ -r ${llamaKeyFile} ]; then
      LLAMA_API_KEY="$(< ${llamaKeyFile})"
      export LLAMA_API_KEY
    fi

    if [ -z "''${URBIT_MCP_COOKIE:-}" ] && [ -r ${urbitCookieFile} ]; then
      URBIT_MCP_COOKIE="$(< ${urbitCookieFile})"
      export URBIT_MCP_COOKIE
    fi
  '';

  # Upstream flake, pinned to a release tag in flake.nix. Both the CLI and the
  # desktop app come from it so they stay on the same version.
  upstream = inputs.opencode-desktop.packages.x86_64-linux;

  # The v2.6.4 nix/hashes.json lists older psychoscript and rune revisions than
  # packages/desktop/Cargo.lock, so the fixed-output fetches fail with hash
  # mismatches. Add the missing entries here. Drop this override once the
  # pinned upstream tag ships a matching hashes.json.
  upstreamHashes =
    (builtins.fromJSON (builtins.readFile "${inputs.opencode-desktop}/nix/hashes.json")).desktop;

  desktopPackage = upstream.desktop.override {
    desktopHashes = upstreamHashes // {
      cargoGit = upstreamHashes.cargoGit // {
        "https://github.com/anomalyco/psychoscript#8e22e3f360341c831c7483b6fa3589da310fd180" =
          "sha256-uTNGxrulqKNyjryYfWK0Aqg3l8W+ufcFyt++iOaTYrM=";
        "https://github.com/anomalyco/rune#0762f0724dee1661040455f44d7d7178e71410d8" =
          "sha256-UKY2nQ8tlkdf3PdCDzo6cz+3F0NGNg/sxqmcXKb7ty0=";
      };
    };
  };

  opencode = pkgs.writeShellScriptBin "opencode" ''
    ${loadKey}
    exec ${lib.getExe upstream.opencode} "$@"
  '';

  opencodeDesktop = pkgs.writeShellScriptBin "opencode-desktop" ''
    ${loadKey}
    exec ${lib.getExe desktopPackage} "$@"
  '';

  # Upstream prod icon (128×128).
  opencodeIcon = pkgs.fetchurl {
    url = "https://raw.githubusercontent.com/anomalyco/opencode/b4147c8d08b2e14554337536f54c6965006b29ca/packages/desktop/icons/prod/128x128.png";
    sha256 = "sha256-nrVtBZgIMHB8i4IisY61DEVQ1nxaN+/7J5NnlftySTg=";
  };

  settings = {
    "$schema" = "https://opencode.ai/config.json";

    model = "nemochonk-local/nemochonk-local";

    # Default to auto-accept (allow) everything that is not explicitly denied.
    permission = {
      "*" = "allow";

      bash = {
        "git status *" = "allow";
        "git diff *" = "allow";
        "nix fmt *" = "allow";
        "nix flake check *" = "ask";
        "nixos-rebuild *" = "ask";
        "git commit *" = "ask";
        "git push *" = "deny";
      };
    };

    # Keep more of shell/edit output inline so the parts are useful when expanded.
    tool_output = {
      max_lines = 5000;
      max_bytes = 262144;
    };

    provider = {
      "perplexity-agent" = {
        npm = "@ai-sdk/open-responses";
        name = "Perplexity Agent API";
        options = {
          name = "perplexity-agent";
          url = "https://api.perplexity.ai/v1/responses";
          apiKey = "{env:PERPLEXITY_API_KEY}";
          headers = {
            "X-Pplx-Integration" = "opencode/1.0";
          };
        };
        models = {
          "anthropic/claude-sonnet-5-5" = {
            name = "Claude Sonnet 5.5";
            # Request reasoning summaries from the provider when available.
            options = {
              reasoningSummary = "auto";
            };
          };
        };
      };

      "qwen-local" = {
        npm = "@ai-sdk/openai-compatible";
        name = "Qwen4 Local";
        env = [ "LLAMA_API_KEY" ];
        options = {
          baseURL = "http://${r730Ip}:8003/v1";
          apiKey = "{env:LLAMA_API_KEY}";
          # llama-server sends no response headers until the first token. Keep
          # long cold prompts from tripping OpenCode's five minute default.
          headerTimeout = false;
        };
        models = {
          "qwen4-local" = {
            name = "Qwen4 35B A3B OBLITERATED (local)";
          };
        };
      };

      "nemochonk-local" = {
        npm = "@ai-sdk/openai-compatible";
        name = "NemoChonk Local";
        env = [ "LLAMA_API_KEY" ];
        options = {
          baseURL = "http://${r730Ip}:8004/v1";
          apiKey = "{env:LLAMA_API_KEY}";
          headerTimeout = false;
        };
        models = {
          "nemochonk-local" = {
            name = "NemoChonk Nano 95B A7B (local)";
            # Without a limit OpenCode does not know the window size and never
            # compacts. Keep context equal to contextLength in
            # hosts/r730/configuration.nix.
            limit = {
              context = 131072;
              output = 16384;
            };
          };
        };
      };
    };

    mcp = {
      github = {
        type = "remote";
        url = "https://api.githubcopilot.com/mcp/";
        enabled = true;
        oauth = false;
        headers = {
          "Authorization" = "Bearer {env:GITHUB_PERSONAL_ACCESS_TOKEN}";
        };
      };

      perplexity = {
        type = "local";
        command = [
          "${pkgs.nodejs}/bin/npx"
          "-y"
          "@perplexity-ai/mcp-server"
        ];
        environment.PERPLEXITY_API_KEY = "{env:PERPLEXITY_API_KEY}";
        enabled = false;
      };

      hasdun-sartec = {
        type = "remote";
        url = "https://urbit.${domain}/mcp";
        enabled = true;
        oauth = false;
        headers = {
          "Cookie" = "urbauth-~hasdun-sartec={env:URBIT_MCP_COOKIE}";
        };
      };
    };
  };

  opencodeConfig = (pkgs.formats.json { }).generate "opencode.json" settings;
in
{
  home.packages = [
    (lib.hiPrio opencode)
    (lib.hiPrio opencodeDesktop)
  ];

  # Install upstream icon into the hicolor theme so the desktop entry can find it.
  home.file.".local/share/icons/hicolor/128x128/apps/ai.opencode.desktop.png".source = opencodeIcon;

  xdg.desktopEntries.opencode-desktop = {
    name = "OpenCode Desktop";
    genericName = "AI Coding Agent";
    comment = "OpenCode desktop app (launched with API keys loaded)";
    exec = "opencode-desktop %U";
    icon = "ai.opencode.desktop"; # matches upstream Linux packaging
    terminal = false;
    categories = [
      "Development"
      "Utility"
    ];
  };

  xdg.configFile."opencode/opencode.json".source = opencodeConfig;
}
