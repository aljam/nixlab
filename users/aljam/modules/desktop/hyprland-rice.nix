{
  pkgs,
  ...
}:

{
  home.packages = with pkgs; [
    grim
    slurp
    wl-clipboard
    cliphist
    hyprpicker
    mako
    rofi-wayland
    swww
  ];

  wayland.windowManager.hyprland = {
    enable = true;

    systemd = {
      enable = true;
      variables = [ "--all" ];
    };

    settings = {
      "$mod" = "SUPER";
      "$terminal" = "kitty";
      "$launcher" = "rofi -show drun";
      "$clipboard" = "cliphist list | rofi -dmenu | cliphist decode | wl-copy";
      "$clipboard-delete" = "cliphist list | rofi -dmenu | cliphist delete";
      "$screenshot" = "grim -g \"$(slurp)\" - | wl-copy";

      monitor = [ ", preferred, auto, 1" ];

      general = {
        gaps_in = 6;
        gaps_out = 10;
        border_size = 2;
        "col.active_border" = "rgba(7aa2f7ee)";
        "col.inactive_border" = "rgba(3b4261aa)";
        layout = "dwindle";
      };

      decoration = {
        rounding = 10;
        active_opacity = 0.96;
        inactive_opacity = 0.90;

        shadow = {
          enabled = true;
          range = 12;
          render_power = 3;
          color = "rgba(00000066)";
        };

        blur = {
          enabled = true;
          size = 5;
          passes = 2;
          vibrancy = 0.17;
        };
      };

      animations = {
        enabled = true;

        bezier = [
          "smooth, 0.25, 0.1, 0.25, 1"
        ];

        animation = [
          "windows, 1, 5, smooth, slide"
          "windowsOut, 1, 5, smooth, slide"
          "fade, 1, 5, smooth"
          "workspaces, 1, 4, smooth, slide"
        ];
      };

      input = {
        kb_layout = "us";
        follow_mouse = 1;

        touchpad = {
          natural_scroll = true;
        };
      };

      misc = {
        force_default_wallpaper = 0;
        disable_hyprland_logo = true;
      };

      windowrule = [
        "float, class:^(pavucontrol)$"
        "float, class:^(nm-connection-editor)$"
        "float, class:^(blueman-manager)$"
        "pin, class:^(pavucontrol)$"
        "pin, class:^(nm-connection-editor)$"
        "pin, class:^(blueman-manager)$"

        "float, title:^(Picture-in-Picture)$"
        "pin, title:^(Picture-in-Picture)$"
        "size 800 450, title:^(Picture-in-Picture)$"
      ];

      bind = [
        "$mod, Return, exec, $terminal"
        "$mod, D, exec, $launcher"
        "$mod, Q, killactive"
        "$mod, F, fullscreen"
        "$mod, V, exec, $clipboard"
        "$mod SHIFT, V, exec, $clipboard-delete"
        "$mod, C, exec, hyprpicker -a | wl-copy"
        "$mod, L, exec, hyprlock"
        "$mod, S, togglespecialworkspace, magic"
        "$mod SHIFT, S, movetoworkspace, special:magic"
        ", Print, exec, $screenshot"

        "$mod, H, movefocus, l"
        "$mod, K, movefocus, u"
        "$mod, J, movefocus, d"

        "$mod, 1, workspace, 1"
        "$mod, 2, workspace, 2"
        "$mod, 3, workspace, 3"
        "$mod, 4, workspace, 4"
        "$mod, 5, workspace, 5"
        "$mod, 6, workspace, 6"
        "$mod, 7, workspace, 7"
        "$mod, 8, workspace, 8"
        "$mod, 9, workspace, 9"

        "$mod SHIFT, 1, movetoworkspace, 1"
        "$mod SHIFT, 2, movetoworkspace, 2"
        "$mod SHIFT, 3, movetoworkspace, 3"
        "$mod SHIFT, 4, movetoworkspace, 4"
        "$mod SHIFT, 5, movetoworkspace, 5"
        "$mod SHIFT, 6, movetoworkspace, 6"
        "$mod SHIFT, 7, movetoworkspace, 7"
        "$mod SHIFT, 8, movetoworkspace, 8"
        "$mod SHIFT, 9, movetoworkspace, 9"
      ];

      bindm = [
        "$mod, mouse:272, movewindow"
        "$mod, mouse:273, resizewindow"
      ];

      exec-once = [
        "swww-daemon"
        "swww img \"$HOME/.config/hypr/wallpaper\""
        "waybar"
        "mako"
        "wl-paste --watch cliphist store"
      ];
    };
  };

  programs.hyprlock.enable = true;

  services.hypridle = {
    enable = true;

    settings = {
      general = {
        after_sleep_cmd = "hyprctl dispatch dpms on";
        ignore_dbus_inhibit = false;
        lock_cmd = "pidof hyprlock || hyprlock";
      };

      listener = [
        {
          timeout = 300;
          on-timeout = "notify-send 'Locking soon' 'Locking in 30 seconds'";
        }
        {
          timeout = 330;
          on-timeout = "pidof hyprlock || hyprlock";
        }
        {
          timeout = 360;
          on-timeout = "hyprctl dispatch dpms off";
          on-resume = "hyprctl dispatch dpms on";
        }
      ];
    };
  };

  programs.waybar = {
    enable = true;

    settings = {
      mainBar = {
        layer = "top";
        position = "bottom";
        height = 38;
        margin-top = 0;
        margin-bottom = 10;
        margin-left = 10;
        margin-right = 10;
        spacing = 6;

        modules-left = [
          "hyprland/workspaces"
          "hyprland/window"
        ];

        modules-center = [ ];

        modules-right = [
          "tray"
          "pulseaudio"
          "network"
          "clock"
        ];

        "hyprland/workspaces" = {
          format = "{icon}";
          on-click = "activate";
        };

        "hyprland/window" = {
          max-length = 48;
          separate-outputs = true;
        };

        clock = {
          format = "{:%H:%M}";
          tooltip-format = "{:%A, %d %B %Y}";
        };

        network = {
          format-wifi = "󰤨 {essid}";
          format-ethernet = "󰈀 {ipaddr}";
          format-disconnected = "󰤭";
        };

        pulseaudio = {
          format = "{icon} {volume}%";
          format-muted = "󰝟";
        };
      };
    };

    style = ''
      * {
        font-family: "Inter";
        font-size: 12px;
      }

      window#waybar {
        background: rgba(20, 22, 30, 0.68);
        border: 1px solid rgba(122, 162, 247, 0.20);
        border-radius: 12px;
        color: #c0caf5;
      }

      #workspaces button {
        color: #565f89;
        border-radius: 8px;
        padding: 0 8px;
      }

      #workspaces button.active {
        background: rgba(122, 162, 247, 0.22);
        color: #c0caf5;
      }

      #window {
        color: #a9b1d6;
      }

      #clock,
      #network,
      #pulseaudio,
      #tray {
        color: #c0caf5;
      }
    '';
  };

  xdg.configFile."mako/config".text = ''
    background-color=#1a1b26ee
    border-color=#7aa2f7
    border-size=1
    border-radius=10
    text-color=#c0caf5
    font=Inter 11
    default-timeout=5000
  '';

  xdg.configFile."rofi/config.rasi".text = ''
    configuration {
      modi = "drun,window";
      show-icons = true;
      font = "Inter 11";
      terminal = "kitty";
    }

    * {
      background-color: rgba(26, 27, 38, 0.92);
      text-color: #c0caf5;
      border-color: #7aa2f7;
      border-radius: 12px;
    }

    element selected {
      background-color: rgba(122, 162, 247, 0.22);
    }
  '';
}
