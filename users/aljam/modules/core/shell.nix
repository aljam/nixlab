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
    '';
    shellAliases = {
      ls = "eza --icons";
      cat = "bat";
      ssh = "ssh";
    };
  };

  programs.zoxide = {
    enable = true;
    enableFishIntegration = true;
  };

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };
}
