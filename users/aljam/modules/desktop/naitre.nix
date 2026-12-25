{ osConfig, pkgs, ... }:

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
  hostGpuEnv = gpuEnv.${osConfig.networking.hostName} or "";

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
    settings = hostGpuEnv + builtins.readFile ./naitre-main.conf;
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
