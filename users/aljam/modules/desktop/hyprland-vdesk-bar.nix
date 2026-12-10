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

    workspace = hyprctl(["activeworkspace"])["id"]
    monitors = hyprctl(["monitors"])
    count = sum(1 for monitor in monitors if not monitor.get("disabled", False))
    count = max(count, 1)

    active = (workspace - 1) // count + 1
    labels = []
    for desk in range(1, 10):
        if desk == active:
            labels.append(f"<span foreground='#89b4fa'><b>{desk}</b></span>")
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
}
