{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:

{
  imports = [
    inputs.nix-flatpak.nixosModules.nix-flatpak
    inputs.nur.modules.nixos.default
    inputs.naitre.nixosModules.naitre
    inputs.dms.nixosModules.dank-material-shell
    inputs.dms-plugin-registry.nixosModules.default

    ../../modules/features/audio.nix
    ../../modules/features/bluetooth.nix
    ../../modules/features/graphics.nix
    ../../modules/features/hyprland.nix
    ../../modules/features/emulation.nix
    ../../modules/features/nas-mount.nix
    ../../modules/features/networking-tools.nix
    ../../modules/features/developer-tools.nix
    ../../modules/features/gaming.nix
    ../../modules/features/gaming-performance.nix
    ../../modules/features/power-profiles.nix
    ../../modules/features/libvirt.nix
    ../../modules/features/virtualbox.nix
    ../../modules/features/flatpak.nix
    ../../modules/features/fonts.nix
    ../../modules/features/recomps.nix
    ../../modules/features/desktop-portals.nix
    ../../modules/features/packet-tracer.nix
    ../../modules/features/talon.nix
    ../../modules/features/node-exporter.nix
    ../../modules/features/restic-backup.nix
    ../../modules/features/baloo-portal-compat.nix
    ../../modules/features/opendeck.nix
    ../../modules/features/nix-alias-browser.nix
    ../../modules/features/tailscale-health.nix
    ../../modules/features/opencode-secret.nix
    ../../modules/features/yubikey.nix
    ../../modules/features/peripherals.nix
    ../../modules/features/printing.nix
    ../../modules/features/secure-boot.nix
    ../../modules/features/syncthing.nix
    ../../users/aljam/modules/features/deploy-keychain.nix
  ];

  nixpkgs.overlays = [
    inputs.nix-cachyos-kernel.overlays.default
    inputs.artcraft.overlays.default
  ];

  home-manager.sharedModules = [
    inputs.plasma-manager.homeModules.plasma-manager
    inputs.naitre.hmModules.naitre
    inputs.dms.homeModules.dank-material-shell
    inputs.dms-plugin-registry.homeModules.default
  ];
  home-manager.users.aljam.programs.plasma.enable = true;

  programs.naitre.enable = true;

  programs.appimage = {
    enable = true;
    binfmt = true;
    package = pkgs.appimage-run.override {
      extraPkgs = pkgs: [ pkgs.libxcrypt-legacy ];
    };
  };

  modules.features.nix-gc.retention = {
    generations = 8;
    age = "30 days";
  };

  boot.kernelPackages = pkgs.cachyosKernels."linuxPackages-cachyos-latest";

  # Allow Nix builds, including NixOS VM integration tests, to use KVM.
  # Firmware must expose SVM/AMD-V on navi and VT-x on oryx.
  nix.settings.extra-sandbox-paths = [ "/dev/kvm" ];

  # Replaces GRUB. Follow docs/runbooks/secure-boot.md before the first rebuild.
  modules.features.secureBoot.enable = true;

  # Compressed swap in RAM, used before the disk swap partition. No hardware
  # watchdog on desktops: see modules/features/reliability.nix.
  modules.features.reliability.zramMemoryPercent = 50;

  networking.networkmanager.enable = true;

  # A desktop app can rewrite ~/.gtkrc-2.0 as a regular file. Home Manager then
  # backs it up on the next activation and fails when the old `.hm-backup` copy
  # still exists, which leaves the whole user environment unapplied.
  home-manager.overwriteBackup = true;

  services.scx-loader = {
    enable = true;
    config = {
      default_sched = "scx_lavd";
      default_mode = "Auto";
    };
  };

  # Prometheus scrapes node-exporter over tailscale0, and tailscaled accepts
  # that traffic itself. Desktops use the iptables firewall backend, which
  # ignores `networking.firewall.extraInputRules`.
  services.tailscale = {
    enable = true;
    useRoutingFeatures = "both";
    extraUpFlags = [ "--accept-routes=true" ];
  };

  modules.features.audio.enable = true;
  modules.features.bluetooth.enable = true;
  modules.features.graphics.enable = true;
  modules.features.hyprland.enable = true;
  modules.features.emulation.enable = true;
  modules.features.nas-mount.enable = true;
  modules.features.networking-tools.enable = true;
  modules.features.gaming.enable = true;
  modules.features.flatpak.enable = true;
  modules.features.fonts.enable = true;
  modules.features.desktop-portals.enable = true;
  modules.features.baloo-portal-compat.enable = true;

  modules.features.tailscale-health.enable = true;
  modules.features.node-exporter.enable = true;
  modules.features.libvirt.enable = true;

  # Servers get smartd from disk-health. Desktops import node-exporter without
  # that module, so keep SMART daemon coverage here.
  services.smartd = {
    enable = true;
    autodetect = true;
  };

  modules.features.restic-backup.enable = true;
  modules.features.restic-backup.jobs.home-directories = {
    paths = [ "/home" ];
    # Steam libraries are re-downloadable and were ~193 GB, which filled the
    # root disk (the repository and the restore test both live there).
    excludes = [
      "/home/*/.local/share/Steam"
      "/home/*/.steam"
      "/home/*/.var/app/com.valvesoftware.Steam"
      "**/steamapps"
    ];
  };

  modules.features.opendeck.enable = true;
  modules.features.nixAliasBrowser.enable = true;

  # Runs as aljam so shared folders stay in the home directory. Pairing is
  # done in the GUI; Nix does not overwrite devices or folders yet.
  modules.features.syncthing = {
    enable = true;
    user = "aljam";
    group = "users";
    dataDir = "/home/aljam";
    configDir = "/home/aljam/.config/syncthing";
    obsidianVault = "/home/aljam/Documents/Obsidian";
  };

  # Default openFirewall opens 1714-1764 to every source, including on the
  # campus laptop. Keep KDE Connect on the same sources as SSH, and also
  # allow the desktop/NAS LAN where navi and oryx sit.
  programs.kdeconnect = {
    enable = true;
    openFirewall = false;
  };
  networking.firewall.extraCommands =
    let
      sources = config.networking.sshAllowedSources ++ [ "${config.networking.subnets.nas}.0/24" ];
    in
    lib.concatMapStringsSep "\n" (s: ''
      iptables -A nixos-fw -p tcp -s ${s} -m multiport --dports 1714:1764 -j nixos-fw-accept
      iptables -A nixos-fw -p udp -s ${s} -m multiport --dports 1714:1764 -j nixos-fw-accept
    '') sources;

  # Installs kdePackages.k3b and the cdrom-group setuid wrappers for
  # cdrdao and cdrecord. The k3b wrapper already puts cdrdao, cdrtools,
  # and dvdplusrwtools on PATH.
  programs.k3b.enable = true;
  users.users.aljam.extraGroups = [ "cdrom" ];

  # Firmware updates from LVFS for UEFI, SSDs, docks and peripherals:
  # `fwupdmgr refresh && fwupdmgr update`. Lives here, not in a hardware
  # module, so every desktop gets it.
  services.fwupd.enable = true;

  # Backlight and media-player control from the CLI. WirePlumber needs no entry:
  # `audio.nix` enables PipeWire, and WirePlumber follows it by default.
  # gparted + ntfs3g: manage and mount NTFS external drives (not boot media).
  environment.systemPackages = with pkgs; [
    brightnessctl
    playerctl
    gparted
    ntfs3g
    inputs.jonabron.packages.x86_64-linux.lookinglass
  ];

  environment.sessionVariables = {
    LOOKINGLASS_HTTP_PORT = "8181";
  };

  modules.features.power-profiles.enable = true;
  modules.features.gaming-performance.enable = true;

  modules.features.opencodeSecret.enable = true;

  # OpenCode Desktop downloads its optional browser (CEF) and Office preview
  # engines at runtime as unpatched glibc executables. nix-ld lets them run;
  # the library list comes from the upstream package.
  programs.nix-ld = {
    enable = true;
    libraries = inputs.opencode-desktop.packages.x86_64-linux.desktop.passthru.nixLdLibraries;
  };

  modules.features.yubikey.enable = true;
  modules.features.peripherals.enable = true;

  modules.features.printing.enable = true;

  modules.features.virtualbox.enable = true;

  modules.features.packetTracer.enable = true;

  modules.features.talon.enable = true;

  modules.features.developerTools.enable = true;

  modules.features.recomps = {
    gen1.enable = true;
    gen2.enable = true;
    pokemonXd.enable = true;
  };

  # Desktops and laptops get the local libvirt GUI.
  modules.features.libvirt.gui.enable = true;

  # Use Betterbird for mail, contacts, and calendars instead of KDE PIM.
  environment.plasma6.excludePackages = with pkgs.kdePackages; [
    akonadi
    akonadi-calendar
    akonadi-contacts
    kdepim-addons
    kdepim-runtime
    kmail
    kmail-account-wizard
    kontact
    korganizer
    kaddressbook
    akregator
    merkuro
  ];
}
