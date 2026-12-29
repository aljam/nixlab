{
  description = "Aljam's Unified Homelab Flake";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nixpkgs-stable.url = "github:nixos/nixpkgs/nixos-26.11";

    nix-cachyos-kernel = {
      url = "github:xddxdd/nix-cachyos-kernel/release";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixos-hardware = {
      url = "github:NixOS/nixos-hardware/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    artcraft = {
      url = "github:Hy4ri/artcraft-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    plasma-manager = {
      url = "github:nix-community/plasma-manager/trunk";
      inputs.home-manager.follows = "home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-flatpak = {
      url = "github:gmodena/nix-flatpak";
    };

    hyprland = {
      url = "github:hyprwm/Hyprland";
    };

    hyprland-virtual-desktops = {
      url = "github:levnikmyskin/hyprland-virtual-desktops";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    opencode-desktop = {
      url = "github:anomalyco/opencode/v2.6.4";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    llama-cpp = {
      url = "github:ggml-org/llama.cpp/80ca635e13fe0baadbb82861e5937b0400ce7ba2";
    };

    nix-minecraft = {
      url = "github:Infinidoge/nix-minecraft";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    maunium-stickerpicker-nix = {
      url = "github:h7x4/maunium-stickerpicker-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    pulsemeeter = {
      url = "github:theRealCarneiro/pulsemeeter";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-alias-browser = {
      url = "github:rezadoz/nix-alias-browser";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    jonabron = {
      url = "github:silrypboltec/jonabron";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    naitre = {
      url = "github:silrypboltec/NaitreHUD?ref=bleeding";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    dms = {
      url = "github:duxlabs-dev/dux-shell";
    };

    dms-plugin-registry = {
      url = "github:duxlabs-dev/dux-plugin-registry";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    urbit-mcp = {
      url = "github:gwbtc/urbit-mcp";
      flake = false;
    };
  };

  outputs =
    { self, nixpkgs, ... }@inputs:
    let
      system = "x86_64-linux";
      inherit (nixpkgs) lib;
      pkgs = nixpkgs.legacyPackages.${system};

      # Shared modules live in modules/roles/, host-specific ones in hosts/.
      mkHost =
        hostname:
        lib.nixosSystem {
          inherit system;
          specialArgs = { inherit inputs hostname; };
          modules = [
            ./modules/roles/common.nix
            ./hosts/${hostname}/configuration.nix
            ./users/aljam/nixos.nix
            { system.configurationRevision = self.rev or self.dirtyRev or ""; }
          ];
        };

      # Recovery installer image. Deliberately not a nixosConfigurations entry:
      # deploy, the host CI matrix and the per-host SOPS checks never see it.
      installerSystem = lib.nixosSystem {
        inherit system;
        modules = [ ./modules/installer ];
      };

      deployHosts = [
        "r820"
        "r730"
        "r730xd"
      ];
    in
    {
      formatter.${system} = pkgs.nixfmt-tree;

      packages.${system} = {
        installer-iso = installerSystem.config.system.build.isoImage;

        firewall-isolation = pkgs.testers.runNixOSTest ./tests/firewall.nix;

        admin-isolation = import ./tests/runtime-isolation.nix {
          inherit pkgs;
          test = "admin-isolation";
        };

        urbit-mcp = pkgs.callPackage ./modules/features/urbit-mcp.nix { src = inputs.urbit-mcp; };
      };

      apps.${system} = import ./scripts/apps.nix { inherit pkgs lib deployHosts; };

      checks.${system} = import ./tests/default.nix {
        inherit
          pkgs
          lib
          self
          system
          deployHosts
          ;
      };

      nixosConfigurations = lib.genAttrs [
        "navi"
        "oryx"
        "r820"
        "r730"
        "r730xd"
      ] mkHost;

      # Course and tooling shells only. Host closures stay unchanged.
      devShells.${system} = {
        math = pkgs.mkShell {
          packages = [
            (pkgs.python3.withPackages (
              ps: with ps; [
                numpy
                scipy
                pandas
                matplotlib
                jupyter
              ]
            ))
          ];
        };

        sec = pkgs.mkShell {
          packages = [
            pkgs.gdb
            pkgs.rizin
            pkgs.binutils
            (pkgs.python3.withPackages (
              ps: with ps; [
                pwntools
                pycryptodome
              ]
            ))
          ];
        };
      };
    };
}
