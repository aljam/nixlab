{
  config,
  pkgs,
  lib,
  ...
}:

{
  assertions = [
    {
      assertion = !(lib.hasInfix "SSH_AUTH_SOCK=" config.programs.fish.interactiveShellInit);
      message = "Fish configuration must not contain Bash-style SSH_AUTH_SOCK assignments; use Fish command substitution with keychain --eval instead.";
    }
  ];

  home.packages = with pkgs; [
    bat
    eza
    fzf
    ripgrep
    tldr
    fd
    btop
    ncdu
    fastfetch
    nix-output-monitor
  ];

  programs.fish = {
    enable = true;
    interactiveShellInit = ''
      set -g fish_greeting ""

      function __nix_alias_browser_widget
          set -l tmp (mktemp)
          command nix-alias-browser -out $tmp </dev/tty >/dev/tty
          if test -s $tmp
              commandline -r -- (string collect < $tmp)
          end
          rm -f $tmp
          commandline -f repaint
      end

      bind \\ej __nix_alias_browser_widget

      command -v fastfetch >/dev/null; and fastfetch
    '';

    shellAliases = {
      ls = "eza --group-directories-first --icons=auto";
      ll = "eza -al --group-directories-first --icons=auto --git";
      lt = "eza --tree --level=2 --group-directories-first --icons=auto --git";
      cat = "bat --paging=never";
      ssh = "ssh";
    };

    functions = {
      nrs = {
        description = "Rebuild NixOS (switch) with nom";
        body = ''
          set -l host (hostname)
          if test -n "$argv[1]"
            set host $argv[1]
          end
          sudo -v
          sudo nixos-rebuild switch --flake ".#$host" 2>&1 | nom
        '';
      };

      nrb = {
        description = "Rebuild NixOS (boot) with nom";
        body = ''
          set -l host (hostname)
          if test -n "$argv[1]"
            set host $argv[1]
          end
          sudo -v
          sudo nixos-rebuild boot --flake ".#$host" 2>&1 | nom
        '';
      };

      nrt = {
        description = "Rebuild NixOS (test) with nom";
        body = ''
          set -l host (hostname)
          if test -n "$argv[1]"
            set host $argv[1]
          end
          sudo -v
          sudo nixos-rebuild test --flake ".#$host" 2>&1 | nom
        '';
      };

      nrd = {
        description = "Rebuild NixOS (dry-activate) with nom";
        body = ''
          set -l host (hostname)
          if test -n "$argv[1]"
            set host $argv[1]
          end
          sudo -v
          sudo nixos-rebuild dry-activate --flake ".#$host" 2>&1 | nom
        '';
      };

      nrbld = {
        description = "Build a NixOS system closure with nom";
        body = ''
          set -l host (hostname)
          if test -n "$argv[1]"
            set host $argv[1]
          end
          nix build ".#nixosConfigurations.$host.config.system.build.toplevel" 2>&1 | nom
        '';
      };
    };
  };

  programs.fzf = {
    enable = true;
    enableFishIntegration = true;
  };

  programs.zoxide = {
    enable = true;
    enableFishIntegration = true;
  };

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  xdg.configFile."fastfetch/logo.txt".text = ''
                      .@hpp
                      "KKP
            ,      ,+;n@nnw,    ,,",
         ,||ppKN|||p##KKNpp|LKp!L@|IN,
       ;L##KKPL|$#KKM"````"TE|IKm`"K@LKp
     ||#KKM` ||#KKP .*||hw,  T|I#N   T||Km
    ||$#K`   |I#KP | |||$##N  @I#KH   ||$#N
    '|I8N    |I#Kb Y@@p##KBKP |I#KN  ,@$#KM
      TPLKm, Y|I8N  "KKKKKK* ||##KL,@$#KKP
        "Kp@bp$p@LKp,     .||p##KH@p#KK*
     U@#Kp`*KKK*Tb@@I#m |.{#KKKM*KKKPT@#Kp
      `*"         `PK#K HI#KM`        `**`
                   IK#K $K#B
           ,Kpp    I#BB IhKKp   p#p,
           "KKKKmp##KKK TKKKKp##KKKM
             `TKKKKKKP`  `*KKKKKKM`
  '';

  xdg.configFile."fastfetch/config.jsonc".text = ''
    {
      "$schema": "https://github.com/fastfetch-cli/fastfetch/raw/dev/doc/json_schema.json",
      "logo": {
        "source": "${config.xdg.configHome}/fastfetch/logo.txt",
        "padding": {
          "top": 1,
          "left": 2,
          "right": 3
        }
      },
      "display": {
        "separator": "  ",
        "color": {
          "keys": "blue",
          "title": "cyan"
        }
      },
      "modules": [
        "title",
        "separator",
        "os",
        "kernel",
        "uptime",
        "packages",
        "shell",
        "terminal",
        "cpu",
        "gpu",
        "memory",
        "disk",
        "localip",
        "break",
        "colors"
      ]
    }
  '';
}
