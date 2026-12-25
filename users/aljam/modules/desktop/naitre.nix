{
  config,
  osConfig,
  pkgs,
  ...
}:

let
  # navi has an AMD GPU (Mesa/RADV); oryx renders on its NVIDIA dGPU (PRIME sync).
  gpuEnv = {
    navi = ''
      env=LIBVA_DRIVER_NAME,radeonsi
      env=__GLX_VENDOR_LIBRARY_NAME,mesa
      env=AMD_VULKAN_ICD,RADV
    '';
    oryx = ''
      env=LIBVA_DRIVER_NAME,nvidia
      env=GBM_BACKEND,nvidia-drm
      env=__GLX_VENDOR_LIBRARY_NAME,nvidia
    '';
  };

  # Same layout as hyprland.nix: LG TV on the left, ultrawide on the right.
  # NaitreHUD parses `monitorrule` positionally (ConfigMonitorRule in
  # parse_config.h), not as key:value pairs:
  #   monitorrule=name,mfact,nmaster,layout,rr,scale,x,y,width,height,refresh
  monitorRules = {
    navi = ''
      monitorrule=DP-2,0.55,1,tile,0,1,4096,0,3440,1440,165
      monitorrule=HDMI-A-1,0.55,1,tile,0,1,0,0,4096,2160,60
    '';
    oryx = ''
      monitorrule=eDP-1,0.55,1,tile,0,1,0,0,1920,1200,165
    '';
  };

  hostName = osConfig.networking.hostName;
  hostConfig = (gpuEnv.${hostName} or "") + (monitorRules.${hostName} or "");

  wallpaperDir = "${config.home.homeDirectory}/Pictures/bg";
  wallpaperIntervalSeconds = 300;
  wallpaperCycle = pkgs.writeShellScript "naitre-wallpaper-cycle" ''
    while true; do
      wallpaper=$(${pkgs.findutils}/bin/find "${wallpaperDir}" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \) | ${pkgs.coreutils}/bin/shuf -n 1)
      if [ -n "$wallpaper" ]; then
        ${config.programs.dank-material-shell.package}/bin/dms ipc call wallpaper set "$wallpaper" || true
      fi
      ${pkgs.coreutils}/bin/sleep ${toString wallpaperIntervalSeconds}
    done
  '';

  sessionVars = builtins.concatStringsSep " " [
    "PATH"
    "WAYLAND_DISPLAY"
    "DISPLAY"
    "XDG_CURRENT_DESKTOP"
    "XDG_SESSION_TYPE"
    "XDG_SESSION_DESKTOP"
    "MANGO_INSTANCE_SIGNATURE"
    "NAITRE_INSTANCE_SIGNATURE"
    "QT_QPA_PLATFORM"
    "QT_QPA_PLATFORMTHEME"
    "QT_WAYLAND_DISABLE_WINDOWDECORATION"
    "GDK_BACKEND"
    "MOZ_ENABLE_WAYLAND"
    "NIXOS_OZONE_WL"
    "ELECTRON_OZONE_PLATFORM_HINT"
    "OZONE_PLATFORM"
    "SDL_VIDEODRIVER"
    "_JAVA_AWT_WM_NONREPARENTING"
    "WINDOW_MANAGER"
  ];
  sessionBootstrap = pkgs.writeShellScript "naitre-session-bootstrap" ''
    exec > >(${pkgs.systemd}/bin/systemd-cat -t naitre-session) 2>&1
    set -x
    ${pkgs.dbus}/bin/dbus-update-activation-environment --systemd ${sessionVars}
    ${pkgs.systemd}/bin/systemctl --user import-environment ${sessionVars}
    ${pkgs.systemd}/bin/systemctl --user start naitre-session.target
  '';
in
{
  wayland.windowManager.naitre = {
    enable = true;
    settings = hostConfig + builtins.readFile ./naitre-main.conf;
    modularize = {
      enable = true;
      additional = ''
        exec-once=${sessionBootstrap}
      '';
    };
  };

  # dux-shell flake Home Manager option namespace.
  programs.dank-material-shell = {
    enable = true;
    systemd = {
      enable = true;
      target = "naitre-session.target";
    };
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

  programs.vicinae = {
    enable = true;
    package = pkgs.vicinae;
    systemd = {
      enable = true;
      autoStart = true;
      target = "naitre-session.target";
      environment.USE_LAYER_SHELL = 1;
    };
  };
}
