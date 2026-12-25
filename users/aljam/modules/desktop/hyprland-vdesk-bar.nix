{
  lib,
  pkgs,
  ...
}:

let
  desks = lib.range 1 9;

  # Lua Hyprland evaluates `hyprctl dispatch` as hl.dispatch(...). The
  # virtual-desktops plugin exposes immediate Lua functions instead, so
  # switching desks from Waybar uses `hyprctl eval`.
  vdesk-eval =
    command: "hyprctl eval 'hl.plugin.virtual_desktops.${command}' && pkill -RTMIN+8 -x waybar";

  waybar-vdesk-cycle = pkgs.writeShellScript "waybar-vdesk-cycle" ''
    exec ${lib.getExe pkgs.python3} - "$1" <<'PY'
    import json
    import subprocess
    import sys

    step = int(sys.argv[1])


    def hyprctl(args):
        return json.loads(subprocess.check_output(["hyprctl", "-j", *args]))


    active_workspace = hyprctl(["activeworkspace"])["id"]
    monitors = hyprctl(["monitors"])
    count = max(sum(1 for monitor in monitors if not monitor.get("disabled", False)), 1)
    active_desk = (active_workspace - 1) // count + 1
    target = ((active_desk - 1 + step) % 9) + 1
    subprocess.check_call(
        ["hyprctl", "eval", f'hl.plugin.virtual_desktops.vdesk("{target}")']
    )
    PY
    pkill -RTMIN+8 -x waybar
  '';

  # One module per virtual desktop so each desk is its own widget that CSS can
  # style. Empty inactive desks print empty JSON text so Waybar hides them.
  waybar-vdesk =
    desk:
    pkgs.writeShellScript "waybar-vdesk-${toString desk}" ''
      exec ${lib.getExe pkgs.python3} - ${toString desk} <<'PY'
      import json
      import subprocess
      import sys

      desk = int(sys.argv[1])


      def hyprctl(args):
          return json.loads(subprocess.check_output(["hyprctl", "-j", *args]))


      active_workspace = hyprctl(["activeworkspace"])["id"]
      monitors = hyprctl(["monitors"])
      clients = hyprctl(["clients"])

      count = max(sum(1 for monitor in monitors if not monitor.get("disabled", False)), 1)
      active_desk = (active_workspace - 1) // count + 1
      first = (desk - 1) * count + 1
      workspaces = set(range(first, first + count))

      windows = []
      for client in clients:
          workspace_id = client.get("workspace", {}).get("id")
          if workspace_id not in workspaces:
              continue
          title = (client.get("title") or "").strip()
          klass = (client.get("class") or "").strip()
          if title and klass:
              windows.append(f"{klass}: {title}")
          elif title or klass:
              windows.append(title or klass)

      if desk != active_desk and not windows:
          print(json.dumps({"text": "", "class": "empty"}))
          raise SystemExit(0)

      if desk == active_desk:
          css_class = "active"
      else:
          css_class = "populated"

      if windows:
          tooltip = "\n".join(windows)
      else:
          tooltip = f"Desk {desk}"

      print(json.dumps({"text": str(desk), "class": css_class, "tooltip": tooltip}))
      PY
    '';

  deskModules = map (desk: "custom/vdesk-${toString desk}") desks;
in
{
  programs.waybar.settings.mainBar = {
    modules-left = lib.mkForce ([ "custom/launcher" ] ++ deskModules ++ [ "hyprland/window" ]);
  }
  // lib.genAttrs deskModules (
    name:
    let
      desk = lib.toInt (lib.last (lib.splitString "-" name));
    in
    {
      exec = "${waybar-vdesk desk}";
      interval = 1;
      signal = 8;
      return-type = "json";
      tooltip = true;
      on-click = vdesk-eval ''vdesk("${toString desk}")'';
      on-scroll-up = "${waybar-vdesk-cycle} -1";
      on-scroll-down = "${waybar-vdesk-cycle} 1";
    }
  );

  programs.waybar.style = lib.mkAfter ''
    ${
      lib.concatMapStringsSep ",\n" (name: "    #${name}") (
        map (desk: "custom-vdesk-${toString desk}") desks
      )
    } {
      min-width: 28px;
      min-height: 28px;
      margin: 6px 2px;
      padding: 0 8px;
      border-radius: 10px;
      font-size: 15px;
      font-weight: 600;
      color: #6c7086;
      background: rgba(30, 30, 46, 0.72);
    }

    ${
      lib.concatMapStringsSep ",\n" (name: "    #${name}.empty") (
        map (desk: "custom-vdesk-${toString desk}") desks
      )
    } {
      min-width: 0;
      min-height: 0;
      margin: 0;
      padding: 0;
      border: none;
      background: transparent;
      font-size: 0;
    }

    ${
      lib.concatMapStringsSep ",\n" (name: "    #${name}.populated") (
        map (desk: "custom-vdesk-${toString desk}") desks
      )
    } {
      color: #cdd6f4;
      background: rgba(30, 30, 46, 0.72);
    }

    ${
      lib.concatMapStringsSep ",\n" (name: "    #${name}:hover") (
        map (desk: "custom-vdesk-${toString desk}") desks
      )
    } {
      background: rgba(137, 180, 250, 0.18);
    }

    ${
      lib.concatMapStringsSep ",\n" (name: "    #${name}.empty:hover") (
        map (desk: "custom-vdesk-${toString desk}") desks
      )
    } {
      background: transparent;
    }

    ${
      lib.concatMapStringsSep ",\n" (name: "    #${name}.active") (
        map (desk: "custom-vdesk-${toString desk}") desks
      )
    } {
      color: #11111b;
      background: #89b4fa;
    }
  '';
}
