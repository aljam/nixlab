{
  lib,
  pkgs,
  ...
}:

let
  desks = lib.range 1 9;

  # One module per virtual desktop so each desk is its own widget that CSS can
  # style. Prints nothing (module hidden) for empty, inactive desks.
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
      workspace_windows = {
          workspace["id"]: workspace.get("windows", 0)
          for workspace in hyprctl(["workspaces"])
      }

      count = max(sum(1 for monitor in monitors if not monitor.get("disabled", False)), 1)
      active_desk = (active_workspace - 1) // count + 1
      first = (desk - 1) * count + 1
      populated = any(workspace_windows.get(workspace, 0) > 0 for workspace in range(first, first + count))

      if desk == active_desk:
          print(json.dumps({"text": str(desk), "class": "active"}))
      elif populated:
          print(json.dumps({"text": str(desk), "class": "inactive"}))
      PY
    '';

  deskModules = map (desk: "custom/vdesk-${toString desk}") desks;
in
{
  programs.waybar.settings.mainBar = {
    modules-left = lib.mkForce (deskModules ++ [ "hyprland/window" ]);
  }
  // lib.genAttrs deskModules (name: {
    exec = "${waybar-vdesk (lib.toInt (lib.last (lib.splitString "-" name)))}";
    interval = 1;
    return-type = "json";
    tooltip = false;
  });

  programs.waybar.style = lib.mkAfter ''
    ${
      lib.concatMapStringsSep ",\n" (name: "    #${name}") (
        map (desk: "custom-vdesk-${toString desk}") desks
      )
    } {
      min-width: 28px;
      min-height: 28px;
      margin: 8px 1px;
      padding: 0;
      border-radius: 8px;
      font-size: 15px;
      font-weight: 600;
      color: #6c7086;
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
