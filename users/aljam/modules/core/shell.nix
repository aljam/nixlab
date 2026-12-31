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
    tldr
    ncdu
    fastfetch
    just
    nvd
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
      nix-clean = "sudo nix-store --gc && sudo nix-collect-garbage -d && nix store optimise";
    };

    # Thin shortcuts for the justfile at the repo root (run them inside the repo).
    shellAbbrs = {
      nrs = "just switch";
      nrb = "just boot";
      nrt = "just test";
      nrd = "just dry";
      nrbld = "just build";
      nrdiff = "just diff";
      nrup = "just update";
      nrpr = "just update-pr";
      nrgc = "just gc";
      nrgen = "just generations";
      nrfmt = "just fmt";
      nrchk = "just check";
      nrroll = "just rollback";
    };
  };

  programs.fzf = {
    enable = true;
    enableFishIntegration = true;
    # Atuin owns history search (Ctrl-R / up-arrow). Keep fzf on Ctrl-T and Alt-C.
    historyWidget.command = "";
  };

  programs.zoxide = {
    enable = true;
    enableFishIntegration = true;
  };

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  programs.atuin = {
    enable = true;
    enableFishIntegration = true;
    settings = {
      auto_sync = false;
      update_check = false;
    };
  };

  programs.starship = {
    enable = true;
    enableFishIntegration = true;
    settings = {
      add_newline = false;
      format = "$directory$git_branch$git_status$nix_shell$direnv$cmd_duration$line_break$character";
      direnv.disabled = false;
      cmd_duration.min_time = 2000;
    };
  };

  programs.tmux = {
    enable = true;
    mouse = true;
    historyLimit = 10000;
    baseIndex = 1;
    escapeTime = 10;
    terminal = "tmux-256color";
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
