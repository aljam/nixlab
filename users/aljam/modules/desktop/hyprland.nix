{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}:

let
  hostName = osConfig.networking.hostName;

  wallpaper-cycle = pkgs.writeShellScriptBin "wallpaper-cycle" ''
    set -euo pipefail
    wallpaper_dir="$HOME/Pictures/bg"
    transition_seconds=2
    interval_seconds=300

    while true; do
      if [ -d "$wallpaper_dir" ]; then
        wallpaper=$(find "$wallpaper_dir" -maxdepth 1 -type f | grep -Ei '[.](jpg|jpeg|png)$' | shuf -n 1)

        if [ -n "$wallpaper" ]; then
          awww img "$wallpaper" --transition-type fade --transition-duration "$transition_seconds"
        fi
      fi

      sleep "$interval_seconds"
    done
  '';

  waybar-weather = pkgs.writeShellScript "waybar-weather" ''
    exec ${lib.getExe pkgs.python3} <<'PY'
    import json
    import urllib.error
    import urllib.request

    def emit(text, tooltip, css_class=""):
        payload = {"text": text, "tooltip": tooltip}
        if css_class:
            payload["class"] = css_class
        print(json.dumps(payload, ensure_ascii=False))

    def fetch(url):
        request = urllib.request.Request(url, headers={"User-Agent": "curl/8"})
        with urllib.request.urlopen(request, timeout=8) as response:
            return response.read().decode("utf-8")

    try:
        compact = fetch("https://wttr.in/?format=%c+%t").strip()
        data = json.loads(fetch("https://wttr.in/?format=j1"))
        current = data["current_condition"][0]
        area = data.get("nearest_area", [{}])[0]
        location = area.get("areaName", [{}])[0].get("value", "")
        desc = current["weatherDesc"][0]["value"]
        lines = [
            f"{location}: {desc}" if location else desc,
            f"{current['temp_C']}°C (feels {current['FeelsLikeC']}°C)",
            f"Humidity {current['humidity']}% · Wind {current['windspeedKmph']} km/h",
        ]
        for day in data.get("weather", [])[:3]:
            hourly = day.get("hourly") or [{}]
            midday = hourly[min(4, len(hourly) - 1)]
            day_desc = midday.get("weatherDesc", [{}])[0].get("value", "")
            date = day.get("date", "")
            avg = day.get("avgtempC", "")
            lines.append(f"{date}: {day_desc} {avg}°C")
        emit(compact or f"{desc} {current['temp_C']}°C", "\n".join(lines))
    except (urllib.error.URLError, TimeoutError, KeyError, IndexError, json.JSONDecodeError, OSError):
        emit("󰖐 --", "Weather unavailable", "unavailable")
    PY
  '';
in
{
  home.packages = with pkgs; [
    wl-clipboard
    cliphist
    grim
    slurp
    wlogout
    awww
    blueman
    networkmanagerapplet
    pavucontrol
    wallpaper-cycle
  ];

  # CopyQ is the Hyprland clipboard-history manager with a tray icon. It is
  # scoped to Hyprland sessions only via the systemd drop-in at the bottom of
  # this module; Plasma keeps using its built-in Klipper.
  services.copyq.enable = true;

  programs.hyprlock = {
    enable = true;

    settings = {
      general.grace = 5;

      background = {
        monitor = "";
        path = "screenshot";
        blur_passes = 2;
        blur_size = 40;
      };

      input-field = {
        monitor = "";
        size = "400 60";
        outline_thickness = 3;
        dots_center = true;
        placeholder_text = "Password";
      };
    };
  };

  services.hypridle = {
    enable = true;

    settings = {
      general = {
        lock_cmd = "pidof hyprlock || hyprlock";
        before_sleep_cmd = "loginctl lock-session";
        ignore_dbus_inhibit = false;
      };

      listener = [
        {
          timeout = 1800;
          on-timeout = "loginctl lock-session";
        }
        {
          timeout = 2100;
          on-timeout = "hyprctl dispatch 'hl.dsp.dpms({action = \"off\"})'";
          on-resume = "hyprctl dispatch 'hl.dsp.dpms({action = \"on\"})'";
        }
      ];
    };
  };

  wayland.windowManager.hyprland = {
    enable = lib.mkDefault true;
    configType = "lua";

    systemd.enable = false;
    settings = { };

    extraLuaFiles.main = {
      autoLoad = true;
      content = ''
        local mainMod = "SUPER"
        local host = "${hostName}"

        if host == "navi" then
          -- LG TV on the left, Samsung ultrawide monitor on the right.
          hl.monitor({
            output = "HDMI-A-1",
            mode = "4096x2160@60",
            position = "0x0",
            scale = 1,
          })

          hl.monitor({
            output = "DP-2",
            mode = "3440x1440@165",
            position = "4096x0",
            scale = 1,
            bitdepth = 10,
            cm = "hdr",
            -- sdr_max_luminance sets SDR white; keep brightness/saturation at defaults.
            sdrbrightness = 1.0,
            sdrsaturation = 1.0,
            sdr_min_luminance = 0.005,
            sdr_max_luminance = 250,
          })
        elseif host == "oryx" then
          -- System76 laptop internal display.
          hl.monitor({
            output = "eDP-1",
            mode = "1920x1200@165",
            position = "0x0",
            scale = 1.0,
          })
        end

        hl.window_rule({
          match = { class = "kitty" },
          fullscreen_state = "0 0",
        })

        hl.window_rule({
          match = { fullscreen = true },
          idle_inhibit = "fullscreen",
        })

        hl.config({
          general = {
            gaps_in = 5,
            gaps_out = 10,
            border_size = 2,
            ["col.active_border"] = "rgba(89b4faee)",
            ["col.inactive_border"] = "rgba(94e2d5ee)",
            layout = "dwindle",
          },

          dwindle = {
            preserve_split = false,
            smart_split = false,
            force_split = 0,
          },

          decoration = {
            rounding = 10,
            active_opacity = 1.0,
            inactive_opacity = 1.0,

            blur = {
              enabled = true,
              size = 5,
              passes = 2,
              vibrancy = 0.1696,
            },
          },

          input = {
            kb_layout = "us",
            follow_mouse = 1,
            touchpad = {
              natural_scroll = true,
            },
          },

          misc = {
            force_default_wallpaper = 0,
            disable_hyprland_logo = true,
            mouse_move_enables_dpms = true,
            key_press_enables_dpms = true,
          },
        })

        if host == "navi" then
          -- Decode SDR apps as Gamma 2.2, including clients tagged sRGB.
          hl.config({
            render = {
              cm_sdr_eotf = 2,
            },
          })
        end

        hl.on("hyprland.start", function()
          hl.exec_cmd("awww-daemon")
          hl.exec_cmd("for i in $(seq 1 10); do awww query >/dev/null 2>&1 && break; sleep 1; done; wallpaper-cycle")
          hl.exec_cmd("waybar")
          hl.exec_cmd("playerctld")
          hl.exec_cmd("blueman-applet")
          hl.exec_cmd("nm-applet")
          hl.exec_cmd("sh -c 'sleep 2; env -u HL_INITIAL_WORKSPACE_TOKEN betterbird'")
        end)

        hl.bind(mainMod .. " + Return", hl.dsp.exec_cmd("kitty"))
        hl.bind(mainMod .. " + D", hl.dsp.exec_cmd("rofi -show drun"))
        hl.bind(mainMod .. " + Q", hl.dsp.window.close())
        hl.bind(mainMod .. " + M", hl.dsp.exec_cmd("wlogout"))
        hl.bind(mainMod .. " + E", hl.dsp.exec_cmd("dolphin"))
        hl.bind(mainMod .. " + V", hl.dsp.window.float())
        hl.bind(mainMod .. " + SHIFT + V", hl.dsp.exec_cmd("copyq toggle"))
        hl.bind(mainMod .. " + P", hl.dsp.window.pseudo())
        hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen())
        hl.bind(mainMod .. " + L", hl.dsp.exec_cmd("loginctl lock-session"))

        hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl set 5%-"))
        hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("brightnessctl set 5%+"))

        hl.bind(mainMod .. " + left", hl.dsp.focus({ direction = "l" }))
        hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "r" }))
        hl.bind(mainMod .. " + up", hl.dsp.focus({ direction = "u" }))
        hl.bind(mainMod .. " + down", hl.dsp.focus({ direction = "d" }))

        for workspace = 1, 9 do
          local id = tostring(workspace)

          hl.bind(mainMod .. " + " .. id, function()
            hl.plugin.virtual_desktops.vdesk(id)
          end)

          hl.bind(mainMod .. " + SHIFT + " .. id, function()
            hl.plugin.virtual_desktops.movetodesk(id)
          end)
        end

        hl.bind(mainMod .. " + S", function()
          hl.exec_cmd("hyprctl dispatch togglespecialworkspace magic")
        end)

        hl.bind(mainMod .. " + SHIFT + S", function()
          hl.exec_cmd("hyprctl dispatch movetoworkspacesilent special:magic")
        end)

        hl.bind(
          "Print",
          hl.dsp.exec_cmd([[sh -c 'mkdir -p "$HOME/Pictures/Screenshots" && f="$HOME/Pictures/Screenshots/$(date +%F_%H-%M-%S).png" && grim -g "$(slurp)" "$f" && wl-copy < "$f"']])
        )
        hl.bind(
          "SHIFT + Print",
          hl.dsp.exec_cmd([[sh -c 'mkdir -p "$HOME/Pictures/Screenshots" && f="$HOME/Pictures/Screenshots/$(date +%F_%H-%M-%S).png" && grim "$f" && wl-copy < "$f"']])
        )

        hl.bind(
          mainMod .. " + mouse_down",
          hl.dsp.focus({ workspace = "e+1" })
        )
        hl.bind(
          mainMod .. " + mouse_up",
          hl.dsp.focus({ workspace = "e-1" })
        )

        hl.bind(
          mainMod .. " + mouse:272",
          hl.dsp.window.drag(),
          { mouse = true }
        )
        hl.bind(
          mainMod .. " + mouse:273",
          hl.dsp.window.resize(),
          { mouse = true }
        )
      '';
    };
  };

  programs.wlogout = {
    enable = true;

    layout = [
      {
        label = "lock";
        action = "loginctl lock-session";
        text = "Lock";
        keybind = "l";
      }
      {
        label = "logout";
        action = "uwsm stop";
        text = "Logout";
        keybind = "e";
      }
      {
        label = "suspend";
        action = "systemctl suspend";
        text = "Suspend";
        keybind = "u";
      }
      {
        label = "hibernate";
        action = "systemctl hibernate";
        text = "Hibernate";
        keybind = "h";
      }
      {
        label = "reboot";
        action = "systemctl reboot";
        text = "Reboot";
        keybind = "r";
      }
      {
        label = "shutdown";
        action = "systemctl poweroff";
        text = "Shutdown";
        keybind = "s";
      }
    ];
  };

  programs.waybar = {
    enable = true;

    settings = {
      mainBar = {
        layer = "top";
        position = "bottom";
        output = if hostName == "navi" then "DP-2" else "eDP-1";
        height = 44;
        margin-top = 0;
        margin-bottom = 10;
        margin-left = 10;
        margin-right = 10;
        spacing = 8;

        modules-left = [
          "custom/launcher"
          "hyprland/workspaces"
          "hyprland/window"
        ];

        modules-center = [
          "mpris"
          "custom/weather"
        ];

        modules-right = [
          "tray"
          "idle_inhibitor"
          "bluetooth"
          "pulseaudio"
          "network"
          "cpu"
          "temperature"
          "memory"
          "disk"
        ]
        ++ lib.optional (hostName != "navi") "battery"
        ++ [
          "clock"
          "custom/power"
        ];

        "hyprland/workspaces" = {
          format = "{id}";
          on-click = "activate";
          sort-by-number = true;
        };

        "hyprland/window" = {
          max-length = 48;
          separate-outputs = true;
        };

        "custom/launcher" = {
          format = "";
          tooltip = true;
          tooltip-format = "Applications";
          on-click = "rofi -show drun";
        };

        mpris = {
          format = "{player_icon} {dynamic}";
          format-paused = "{status_icon} {dynamic}";
          dynamic-len = 28;
          player-icons = {
            default = "󰐊";
          };
          status-icons = {
            paused = "󰏤";
          };
        };

        "custom/weather" = {
          exec = "${waybar-weather}";
          interval = 600;
          return-type = "json";
          signal = 9;
          tooltip = true;
          on-click = "pkill -RTMIN+9 -x waybar";
        };

        idle_inhibitor = {
          format = "{icon}";
          format-icons = {
            activated = "󰅶";
            deactivated = "󰾪";
          };
          tooltip-format-activated = "Idle inhibitor on";
          tooltip-format-deactivated = "Idle inhibitor off";
        };

        bluetooth = {
          format = "󰂯";
          format-disabled = "󰂲";
          format-off = "󰂲";
          format-on = "󰂯";
          format-connected = "󰂱 {device_alias}";
          tooltip-format = "Bluetooth {status}";
          tooltip-format-connected = "{device_enumerate}";
          tooltip-format-enumerate-connected = "{device_alias}";
          on-click = "blueman-manager";
        };

        cpu = {
          format = "󰻠 {usage}%";
          interval = 5;
          on-click = "kitty -e htop";
        };

        temperature = {
          hwmon-path = "/sys/class/thermal/thermal_zone0/temp";
          critical-threshold = 90;
          format = "󰔏 {temperatureC}°C";
          on-click = "kitty -e htop";
        };

        memory = {
          format = "󰍛 {percentage}%";
          interval = 30;
          on-click = "kitty -e htop";
        };

        disk = {
          path = "/";
          interval = 30;
          format = "󰋊 {percentage_used}%";
          tooltip-format = "{used} used / {free} free / {total} total";
          on-click = "kitty -e ncdu /";
        };

        battery = {
          states = {
            warning = 30;
            critical = 15;
          };
          format = "{icon} {capacity}%";
          format-charging = "󰂄 {capacity}%";
          format-plugged = "󰚥 {capacity}%";
          format-icons = [
            "󰁺"
            "󰁻"
            "󰁼"
            "󰁽"
            "󰁾"
            "󰁿"
            "󰂀"
            "󰂁"
            "󰂂"
            "󰁹"
          ];
          interval = 30;
        };

        network = {
          format-wifi = "󰤨 {essid}";
          format-ethernet = "󰈀 {ipaddr}";
          format-disconnected = "󰤭";
          tooltip-format-wifi = "{essid} ({signalStrength}%)\n{ifname} · {ipaddr}";
          tooltip-format-ethernet = "{ifname} · {ipaddr}";
          tooltip-format-disconnected = "Disconnected";
          on-click = "nm-connection-editor";
        };

        pulseaudio = {
          format = "{icon} {volume}%";
          format-muted = "󰝟";
          format-icons = {
            headphone = "󰋋";
            headset = "󰋎";
            speaker = "󰓃";
            default = [
              "󰕿"
              "󰖀"
              "󰕾"
            ];
          };
          scroll-step = 5;
          on-click = "pavucontrol";
          on-click-right = "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle";
        };

        clock = {
          format = "󰥔 {:%H:%M}";
          format-alt = "󰃭 {:%a %b %d  %H:%M}";
          tooltip = true;
          tooltip-format = "<big>{:%A, %d %B %Y}</big>\n<tt>{calendar}</tt>";

          calendar = {
            mode = "month";
            weeks-pos = "right";

            format = {
              months = "<span foreground='#89b4fa'><b>{}</b></span>";
              days = "<span foreground='#89b4fa'><b>{}</b></span>";
              weeks = "<span foreground='#89b4fa'><b>{}</b></span>";
              weekdays = "<span foreground='#89b4fa'><b>{}</b></span>";
            };
          };

          actions = {
            on-scroll-up = "shift_up";
            on-scroll-down = "shift_down";
            on-click-right = "mode";
          };
        };

        "custom/power" = {
          format = "⏻";
          tooltip = true;
          tooltip-format = "Power menu";
          on-click = "wlogout";
        };
      };
    };

    style = ''
      * {
        font-family: "Inter", "JetBrainsMono Nerd Font", sans-serif;
        font-size: 14px;
        min-height: 0;
      }

      window#waybar {
        background-color: rgba(17, 17, 27, 0.88);
        border: 1px solid rgba(137, 180, 250, 0.20);
        border-radius: 14px;
        color: #cdd6f4;
      }

      .modules-left {
        margin-left: 14px;
      }

      .modules-right {
        margin-right: 14px;
      }

      #workspaces button {
        padding: 0 8px;
        margin: 0 2px;
        color: #6c7086;
        background: transparent;
        border: none;
        border-radius: 8px;
      }

      #workspaces button.active {
        color: #11111b;
        background: #89b4fa;
        min-width: 28px;
        min-height: 28px;
        font-weight: 600;
      }

      #workspaces button.urgent {
        color: #f38ba8;
      }

      #window {
        color: #a6adc8;
        background: rgba(30, 30, 46, 0.72);
        border-radius: 10px;
        margin: 6px 2px;
        padding: 0 10px;
      }

      #window.empty,
      window#waybar.empty #window {
        background: transparent;
        border: none;
        padding: 0;
        margin: 0;
      }

      #custom-launcher,
      #mpris,
      #custom-weather,
      #tray,
      #idle_inhibitor,
      #bluetooth,
      #pulseaudio,
      #network,
      #cpu,
      #temperature,
      #memory,
      #disk,
      #battery,
      #clock,
      #custom-power {
        color: #cdd6f4;
        background: rgba(30, 30, 46, 0.72);
        border-radius: 10px;
        margin: 6px 2px;
        padding: 0 10px;
      }

      #custom-launcher:hover,
      #mpris:hover,
      #custom-weather:hover,
      #tray:hover,
      #idle_inhibitor:hover,
      #bluetooth:hover,
      #pulseaudio:hover,
      #network:hover,
      #cpu:hover,
      #temperature:hover,
      #memory:hover,
      #disk:hover,
      #battery:hover,
      #clock:hover,
      #custom-power:hover,
      #window:hover {
        background: rgba(137, 180, 250, 0.18);
      }

      #custom-launcher,
      #clock {
        color: #89b4fa;
      }

      #custom-launcher {
        font-family: "JetBrainsMono Nerd Font Propo", "JetBrainsMono NFP", sans-serif;
        font-size: 22px;
        min-width: 32px;
        min-height: 32px;
        padding: 0 10px;
      }

      #mpris {
        color: #cba6f7;
      }

      #custom-weather {
        color: #89dceb;
      }

      #idle_inhibitor.activated {
        color: #f9e2af;
      }

      #bluetooth {
        color: #89dceb;
      }

      #bluetooth.connected {
        color: #74c7ec;
      }

      #pulseaudio {
        color: #cba6f7;
      }

      #network {
        color: #94e2d5;
      }

      #temperature {
        color: #fab387;
      }

      #battery {
        color: #a6e3a1;
      }

      #custom-power {
        color: #f38ba8;
      }

      #custom-power:hover {
        background: rgba(243, 139, 168, 0.22);
        color: #f38ba8;
      }

      #temperature.critical,
      #battery.critical,
      #custom-weather.unavailable {
        color: #f38ba8;
      }

      #battery.warning:not(.critical) {
        color: #f9e2af;
      }

      #pulseaudio.muted,
      #network.disconnected,
      #bluetooth.off,
      #bluetooth.disabled {
        color: #f38ba8;
      }
    '';
  };

  programs.rofi.enable = true;

  xdg.configFile."rofi/config.rasi".text = ''
    configuration {
      modi: "drun,window";
      show-icons: true;
      font: "Inter 12";
      terminal: "kitty";
    }

    * {
      background-color: transparent;
      text-color: #cdd6f4;
    }

    window {
      width: 700px;
      padding: 16px;
      background-color: rgba(11, 11, 17, 0.96);
      border: 1px;
      border-color: rgba(137, 180, 250, 0.35);
      border-radius: 14px;
    }

    mainbox {
      background-color: transparent;
    }

    inputbar {
      children: [ prompt, entry ];
      spacing: 8px;
      background-color: rgba(24, 24, 37, 0.96);
      border-radius: 10px;
      padding: 10px;
      margin: 0 0 12px 0;
    }

    prompt {
      text-color: #89b4fa;
    }

    entry {
      placeholder: "Search";
      placeholder-color: #6c7086;
      text-color: #ffffff;
    }

    listview {
      border: 0;
      spacing: 4px;
    }

    element {
      border-radius: 10px;
      padding: 8px;
    }

    element normal.normal,
    element alternate.normal {
      background-color: transparent;
      text-color: #cdd6f4;
    }

    element selected.normal {
      background-color: rgba(137, 180, 250, 0.18);
    }

    element-icon {
      size: 28px;
      margin: 0 12px 0 0;
    }

    element-text {
      text-color: inherit;
    }
  '';

  programs.plasma.kwin.virtualDesktops = {
    number = 9;
    rows = 3;
  };

  services.mako = {
    enable = true;

    settings = {
      font = "Inter 10";
      background-color = "#1e1e2e";
      text-color = "#cdd6f4";
      border-color = "#89b4fa";
      border-size = 2;
      border-radius = 10;
      default-timeout = 5000;
    };
  };

  xdg.configFile."systemd/user/mako.service.d/10-hyprland-only.conf".text = ''
    [Service]
    ExecCondition=
    ExecCondition=/bin/sh -c '[ "$XDG_CURRENT_DESKTOP" = Hyprland ]'
  '';

  # CopyQ is the Hyprland clipboard-history manager with a tray icon. Scope it
  # to Hyprland sessions only; under Plasma the service condition fails and the
  # unit is skipped, leaving Klipper in charge. Toggle history with SUPER+SHIFT+V.
  xdg.configFile."systemd/user/copyq.service.d/10-hyprland-only.conf".text = ''
    [Service]
    ExecCondition=
    ExecCondition=/bin/sh -c '[ "$XDG_CURRENT_DESKTOP" = Hyprland ]'
  '';
}
