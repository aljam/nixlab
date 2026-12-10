{
  lib,
  pkgs,
  ...
}:

let
  waybar-vdesk = pkgs.writeShellScript "waybar-vdesk" ''
    exec ${lib.getExe pkgs.python3} - <<'PY'
    import json
    import subprocess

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

    labels = []
    for desk in range(1, 10):
        first = (desk - 1) * count + 1
        last = first + count
        populated = any(workspace_windows.get(workspace, 0) > 0 for workspace in range(first, last))
        if not populated and desk != active_desk:
            continue

        if desk == active_desk:
            labels.append(f"<span foreground='#89b4fa'>{desk}</span>")
        else:
            labels.append(f"<span foreground='#6c7086'>{desk}</span>")

    print(" ".join(labels))
    PY
  '';
in
{
  programs.waybar.settings.mainBar = {
    modules-left = lib.mkForce [
      "custom/vdesk"
      "hyprland/window"
    ];

    "custom/vdesk" = {
      exec = "${waybar-vdesk}";
      interval = 1;
      markup = "pango";
      tooltip = false;
    };
  };

  programs.waybar.style = lib.mkAfter ''
    #custom-vdesk {
      font-size: 16px;
      font-weight: 600;
      padding: 0 14px;
      margin: 0;
    }
  '';
}
