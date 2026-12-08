{
  inputs,
  config,
  lib,
  pkgs,
  ...
}:

let
  system = pkgs.stdenv.hostPlatform.system;
  waybarVd = inputs.waybar-vd.packages.${system}.waybar-vd;
in
{
  home.packages = with pkgs; [
    wl-clipboard
    cliphist
    grim
    slurp
    wlogout
    waybarVd
  ];

  wayland.windowManager.hyprland = {
    enable = lib.mkDefault true;
    configType = "lua";

    plugins = [
      inputs.hyprland-virtual-desktops.packages.${system}.virtual-desktops
    ];

    # UWSM owns Hyprland session startup through the NixOS module.
    # Enabling Home Manager's systemd integration would conflict with UWSM.
    systemd.enable = false;

    # Keep Home Manager from generating hyprlang-style configuration into
    # hyprland.lua. The actual configuration is the autoloaded Lua module below.
    settings = { };

    extraLuaFiles.main = {
      autoLoad = true;
      content = ''
        local mainMod = "SUPER"

        -- LG TV on the left, Samsung ultrawide monitor on the right.
        hl.monitor({
          output = "HDMI-A-1",
          mode = "3840x2160@60",
          position = "0x0",
          scale = 1,
        })

        hl.monitor({
          output = "DP-2",
          mode = "3440x1440@165",
          position = "3440x0",
          scale = 1,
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
          },

          plugin = {
            ["virtual_desktops"] = {
              cycleworkspaces = 0,
              rememberlayout = "size",
              notifyinit = 0,
              monitor_order = "HDMI-A-1,DP-2",
            },
          },
        })

        hl.on("hyprland.start", function()
          hl.exec_cmd("hyprpaper")
          hl.exec_cmd("waybar")
        end)

        hl.bind(mainMod .. " + Return", hl.dsp.exec_cmd("kitty"))
        hl.bind(mainMod .. " + D", hl.dsp.exec_cmd("rofi -show drun"))
        hl.bind(mainMod .. " + Q", hl.dsp.window.close())
        hl.bind(mainMod .. " + M", hl.dsp.exec_cmd("wlogout"))
        hl.bind(mainMod .. " + E", hl.dsp.exec_cmd("dolphin"))
        hl.bind(mainMod .. " + V", hl.dsp.window.float())
        hl.bind(mainMod .. " + P", hl.dsp.window.pseudo())
        hl.bind(mainMod .. " + J", hl.dsp.layout("togglesplit"))
        hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen())

        hl.bind(mainMod .. " + left", hl.dsp.focus({ direction = "l" }))
        hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "r" }))
        hl.bind(mainMod .. " + up", hl.dsp.focus({ direction = "u" }))
        hl.bind(mainMod .. " + down", hl.dsp.focus({ direction = "d" }))

        for vdesk = 1, 9 do
          local id = tostring(vdesk)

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
          mainMod .. " + Print",
          hl.dsp.exec_cmd('grim -g "$(slurp)" - | wl-copy')
        )
        hl.bind(
          mainMod .. " + SHIFT + Print",
          hl.dsp.exec_cmd("grim - | wl-copy")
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

  services.hyprpaper = {
    enable = true;

    settings = {
      splash = false;

      wallpaper = [
        {
          monitor = "";
          path = "~/Pictures/bg";
          fit_mode = "cover";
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
        height = 44;

        modules-left = [
          "cffi/virtual-desktops"
          "hyprland/window"
        ];

        modules-right = [
          "tray"
          "pulseaudio"
          "network"
          "clock"
        ];

        "cffi/virtual-desktops" = {
          module_path = "${waybarVd}/lib/libwaybar_vd.so";
          format = "{id}";
          show_empty = true;
          separator = " ";
          sort_by = "number";
        };
      };
    };

    style = ''
      * {
        font-family: "Inter";
        font-size: 14px;
        min-height: 0;
      }

      window#waybar {
        background-color: rgba(30, 30, 46, 0.85);
        border: 1px solid rgba(137, 180, 250, 0.20);
        border-radius: 12px;
        color: #cdd6f4;
      }

      #waybar-vd {
        padding: 0 6px;
      }

      #waybar-vd button {
        background: none;
        border: none;
        box-shadow: none;
        padding: 2px 10px;
        margin: 0 2px;
        border-radius: 8px;
        color: #6c7086;
        font-weight: normal;
        transition: all 0.15s ease;
      }

      #waybar-vd button.vdesk-focused {
        background-color: rgba(137, 180, 250, 0.22);
        color: #cdd6f4;
        font-weight: bold;
      }

      #waybar-vd button.hover {
        background-color: rgba(137, 180, 250, 0.12);
        color: #cdd6f4;
      }

      #window {
        color: #a6adc8;
      }

      #clock,
      #network,
      #pulseaudio,
      #tray {
        color: #cdd6f4;
      }
    '';
  };

  programs.rofi.enable = true;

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

  # Restrict the packaged mako user service to Hyprland sessions without
  # replacing its ExecStart or other upstream unit settings.
  xdg.configFile."systemd/user/mako.service.d/10-hyprland-only.conf".text = ''
    [Service]
    ExecCondition=
    ExecCondition=/bin/sh -c '[ "$XDG_CURRENT_DESKTOP" = Hyprland ]'
  '';
}
