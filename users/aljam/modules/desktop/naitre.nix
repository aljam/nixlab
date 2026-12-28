{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}:

let
  # navi has an AMD GPU (Mesa/RADV); oryx renders on its NVIDIA dGPU (PRIME sync).
  gpuEnv = {
    navi = ''
      !:=env.LIBVA_DRIVER_NAME=radeonsi=:!
      !:=env.__GLX_VENDOR_LIBRARY_NAME=mesa=:!
      !:=env.AMD_VULKAN_ICD=RADV=:!
    '';
    oryx = ''
      !:=env.LIBVA_DRIVER_NAME=nvidia=:!
      !:=env.GBM_BACKEND=nvidia-drm=:!
      !:=env.__GLX_VENDOR_LIBRARY_NAME=nvidia=:!
    '';
  };

  # Same layout as hyprland.nix: LG TV on the left, ultrawide on the right.
  monitorRules = {
    navi = ''
      !:< host_monitors:monitors
        DP-2     -> size=3440x1440@165, x=4096, y=0, layout=tile, master.size=0.55, master.count=1
        HDMI-A-1 -> size=4096x2160@60, x=0, y=0, layout=tile, master.size=0.55, master.count=1
      >:!
    '';
    oryx = ''
      !:< host_monitors:monitors
        eDP-1 -> size=1920x1200@165, x=0, y=0, layout=tile, master.size=0.55, master.count=1
      >:!
    '';
  };

  hostName = osConfig.networking.hostName;
  hostConfig = (gpuEnv.${hostName} or "") + (monitorRules.${hostName} or "");
  dmsLock = "${config.programs.dank-material-shell.package}/bin/dms ipc call lock lock";
  wlopmOff = "${pkgs.wlopm}/bin/wlopm --off '*'";
  wlopmOn = "${pkgs.wlopm}/bin/wlopm --on '*'";

  wallpaperDir = "${config.home.homeDirectory}/Pictures/bg";
  wallpaperIntervalSeconds = 300;
  # grim writes HDR/10-bit captures as if they were SDR, which looks faded.
  # Tonemap only when the PNG is 16-bit or tagged PQ/HLG so SDR shots stay untouched.
  screenshot = pkgs.writeShellApplication {
    name = "naitre-screenshot";
    runtimeInputs = with pkgs; [
      coreutils
      ffmpeg
      grim
      slurp
      wl-clipboard
    ];
    text = ''
      mode="''${1:-region}"
      dir="$HOME/Pictures/Screenshots"
      mkdir -p "$dir"
      file="$dir/$(date +%F_%H-%M-%S).png"

      case "$mode" in
        region)
          geometry="$(slurp)" || exit 0
          if [ -z "$geometry" ]; then
            exit 0
          fi
          grim -g "$geometry" "$file"
          ;;
        full)
          grim "$file"
          ;;
        *)
          echo "usage: naitre-screenshot [region|full]" >&2
          exit 2
          ;;
      esac

      pix_fmt="$(ffprobe -v error -select_streams v:0 -show_entries stream=pix_fmt -of csv=p=0 "$file" || true)"
      color_transfer="$(ffprobe -v error -select_streams v:0 -show_entries stream=color_transfer -of csv=p=0 "$file" || true)"
      case "$pix_fmt:$color_transfer" in
        *48*|*64*|*:smpte2084|*:smpte428|*:arib-std-b67)
          tmp="$file.sdr.png"
          ffmpeg -hide_banner -loglevel error -y -i "$file" \
            -vf "zscale=transfer=bt709:primaries=bt709:matrix=bt709:range=full:rangein=full:transferin=smpte2084:primariesin=bt2020:matrixin=bt2020nc" \
            -frames:v 1 -update 1 "$tmp"
          mv "$tmp" "$file"
          ;;
      esac

      wl-copy < "$file"
    '';
  };
  wallpaperCycle = pkgs.writeShellScript "naitre-wallpaper-cycle" ''
    while true; do
      wallpaper=$(${pkgs.findutils}/bin/find "${wallpaperDir}" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \) | ${pkgs.coreutils}/bin/shuf -n 1)
      if [ -n "$wallpaper" ]; then
        ${config.programs.dank-material-shell.package}/bin/dms ipc call wallpaper set "$wallpaper" || true
      fi
      ${pkgs.coreutils}/bin/sleep ${toString wallpaperIntervalSeconds}
    done
  '';
in
{
  # Requires the naitre flake input to be updated (`nix flake update naitre`):
  # the module's systemd.enable (default on) now does the session bootstrap.
  wayland.windowManager.naitre = {
    enable = true;
    settings = builtins.readFile ./naitre-main.AKUTEN + hostConfig;
  };

  home.packages = [ screenshot ];

  # dux-shell flake Home Manager option namespace.
  programs.dank-material-shell = {
    enable = true;
    systemd = {
      enable = true;
      target = "naitre-session.target";
    };
    plugins = {
      dankKDEConnect.enable = true;
      nixMonitor.enable = true;
      tailscaleDashboard.enable = true;
      mangoWmLayoutManager.enable = true;
      obsidianSearch.enable = true;
      dankUpsMonitor.enable = false;
    }
    // lib.optionalAttrs (hostName == "navi") {
      amdGpuMonitorRevive.enable = true;
    };
  };

  # tailscaleDashboard shells out to python3; wlopm powers displays off from swayidle.
  home.packages = [
    pkgs.python3
    pkgs.wlopm
  ];

  # DMS already registers a Quickshell polkit agent with dms.service, which is
  # bound to naitre-session.target. Do not also start the KDE agent here.
  #
  # hypridle is WantedBy graphical-session.target, and naitre-session.target
  # binds to that target. Skip hypridle in NaitreHUD so its hyprlock/hyprctl
  # actions do not run beside the DMS locker.
  xdg.configFile."systemd/user/hypridle.service.d/10-not-naitre.conf".text = ''
    [Service]
    ExecCondition=
    ExecCondition=${pkgs.runtimeShell} -c '[ "$XDG_CURRENT_DESKTOP" != naitre ]'
  '';

  # Idle lock for NaitreHUD only. Timeouts match hyprland.nix. DMS owns the
  # lock screen; swayidle talks to it over IPC and never calls hyprctl.
  services.swayidle = {
    enable = true;
    systemdTargets = [ "naitre-session.target" ];
    timeouts = [
      {
        timeout = 1800;
        command = dmsLock;
      }
      {
        timeout = 2100;
        command = wlopmOff;
        resumeCommand = wlopmOn;
      }
    ];
    events = {
      lock = dmsLock;
      before-sleep = dmsLock;
    };
  };

  systemd.user.services.swayidle.Unit = {
    After = lib.mkAfter [ "dms.service" ];
    Wants = [ "dms.service" ];
  };

  # DMS already registers a Quickshell polkit agent with dms.service, which is
  # bound to naitre-session.target. Do not also start the KDE agent here.
  #
  # hypridle is WantedBy graphical-session.target, and naitre-session.target
  # binds to that target. Skip hypridle in NaitreHUD so its hyprlock/hyprctl
  # actions do not run beside the DMS locker.
  xdg.configFile."systemd/user/hypridle.service.d/10-not-naitre.conf".text = ''
    [Service]
    ExecCondition=
    ExecCondition=${pkgs.runtimeShell} -c '[ "$XDG_CURRENT_DESKTOP" != naitre ]'
  '';

  # Idle lock for NaitreHUD only. Timeouts match hyprland.nix. DMS owns the
  # lock screen; swayidle talks to it over IPC and never calls hyprctl.
  services.swayidle = {
    enable = true;
    systemdTargets = [ "naitre-session.target" ];
    timeouts = [
      {
        timeout = 1800;
        command = dmsLock;
      }
    ];
    events = {
      lock = dmsLock;
      before-sleep = dmsLock;
    };
  };

  systemd.user.services.swayidle.Unit = {
    After = lib.mkAfter [ "dms.service" ];
    Wants = [ "dms.service" ];
  };

  # naitre only: naitre-session.target is never active in Hyprland or Plasma
  # sessions. The flake's DMS module has no session/settings options, so the
  # 5-minute random cycle runs as a small user service over DMS IPC.
  systemd.user.services.naitre-wallpaper-cycle = {
    Unit = {
      Description = "Set a random wallpaper from ${wallpaperDir} every ${toString wallpaperIntervalSeconds}s";
      PartOf = [ "naitre-session.target" ];
      After = [
        "naitre-session.target"
        "dms.service"
      ];
    };
    Service = {
      ExecStart = "${wallpaperCycle}";
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = [ "naitre-session.target" ];
  };
}
