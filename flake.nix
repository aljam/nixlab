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

    vicinae = {
      url = "github:vicinaehq/vicinae";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    urbit-mcp = {
      url = "github:gwbtc/urbit-mcp";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      nixpkgs-stable,
      home-manager,
      plasma-manager,
      disko,
      sops-nix,
      nix-cachyos-kernel,
      nur,
      artcraft,
      nix-flatpak,
      nixos-hardware,
      llama-cpp,
      jonabron,
      naitre,
      ...
    }@inputs:
    let
      system = "x86_64-linux";
      inherit (nixpkgs) lib;

      pkgs = nixpkgs.legacyPackages.${system};

      pkgs-stable = import nixpkgs-stable {
        inherit system;
        config.allowUnfree = true;
      };

      stablePackages = {
        lutris = pkgs-stable.lutris;
      };

      mkHost =
        {
          hostname,
          extraModules ? [ ],
        }:
        lib.nixosSystem {
          inherit system;

          specialArgs = {
            inherit inputs stablePackages hostname;
          };

          modules =
            commonModules { inherit hostname; }
            ++ [
              ./hosts/${hostname}/configuration.nix
              ./users/aljam/nixos.nix
              {
                system.configurationRevision = self.rev or self.dirtyRev or "";
              }
            ]
            ++ extraModules;
        };

      commonModules =
        { hostname }:
        [
          ./modules/features/nix-gc
          ./modules/roles/common.nix
          ./modules/features/deploy-user.nix

          sops-nix.nixosModules.sops

          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.backupFileExtension = "hm-backup";
            home-manager.users.aljam = import ./users/aljam/home.nix;
            home-manager.extraSpecialArgs = {
              inherit inputs stablePackages hostname;
            };
          }

          {
            roles.security.deployUser.enable = true;
          }

          {
            modules.features.nix-gc = {
              enable = true;
              schedule = "Sun 03:00";

              retention = {
                generations = 4;
                age = "14 days";
              };
            };
          }
        ];

      desktopModules = [
        {
          modules.features.nix-gc = {
            retention = {
              generations = lib.mkForce 8;
              age = lib.mkForce "30 days";
            };
          };

          home-manager.sharedModules = [
            plasma-manager.homeModules.plasma-manager
            naitre.hmModules.naitre
            inputs.dms.homeModules.dank-material-shell
            inputs.dms-plugin-registry.homeModules.default
            inputs.vicinae.homeManagerModules.default
          ];

          programs.naitre.enable = true;

          home-manager.users.aljam.programs.plasma.enable = true;

          programs.appimage = {
            enable = true;
            binfmt = true;
            package = pkgs.appimage-run.override {
              extraPkgs = pkgs: [ pkgs.libxcrypt-legacy ];
            };
          };

          nixpkgs.overlays = [
            nix-cachyos-kernel.overlays.default
            artcraft.overlays.default
          ];
        }

        nix-flatpak.nixosModules.nix-flatpak
        nur.modules.nixos.default
        naitre.nixosModules.naitre
        inputs.dms.nixosModules.dank-material-shell
        inputs.dms-plugin-registry.nixosModules.default
      ];

      diskoModule = disko.nixosModules.disko;

      hostConfigurations = {
        navi = mkHost {
          hostname = "navi";
          extraModules = desktopModules;
        };

        oryx = mkHost {
          hostname = "oryx";
          extraModules = desktopModules ++ [
            nixos-hardware.nixosModules.system76
          ];
        };

        r820 = mkHost {
          hostname = "r820";
          extraModules = [ ];
        };

        r730 = mkHost {
          hostname = "r730";
          extraModules = [ diskoModule ];
        };

        r730xd = mkHost {
          hostname = "r730xd";
          extraModules = [ diskoModule ];
        };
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
          pkgs = pkgs;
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

      nixosConfigurations = hostConfigurations;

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
