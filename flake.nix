{
  description = "Aljam's Unified Homelab Flake";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nixpkgs-stable.url = "github:nixos/nixpkgs/nixos-25.11";

    nix-cachyos-kernel = {
      url = "github:xddxdd/nix-cachyos-kernel/release";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixos-hardware = {
      url = "github:NixOS/nixos-hardware/master";
    };

    artcraft = {
      url = "github:Hy4ri/artcraft-flake";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
    };

    plasma-manager = {
      url = "github:nix-community/plasma-manager/trunk";
      inputs.home-manager.follows = "home-manager";
    };

    disko = {
      url = "github:nix-community/disko";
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

    waybar-vd = {
      url = "github:lz37/nur";
    };

    nur = {
      url = "github:nix-community/NUR";
    };

    opencode-desktop = {
      url = "github:tomsch/opencode-desktop-nix";
    };

    llama-cpp = {
      url = "github:ggml-org/llama.cpp/b12611";
    };

    nix-minecraft = {
      url = "github:Infinidoge/nix-minecraft";
    };

    maunium-stickerpicker-nix = {
      url = "github:h7x4/maunium-stickerpicker-nix";
    };

    pulsemeeter = {
      url = "github:theRealCarneiro/pulsemeeter";
    };

    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
    };

    nix-alias-browser = {
      url = "github:rezadoz/nix-alias-browser";
    };

    jonabron = {
      url = "github:silrypboltec/jonabron";
    };

    sekka = {
      url = "github:bitemyapp/sekka";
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
      sekka,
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

      # Pinned sources for the Git dependencies that urbit-mcp's build.zig
      # would otherwise fetch with `git` at build time (impossible in the Nix
      # sandbox). Commits match the `dependencies` table in its build.zig.
      urbitMcpUrbitSrc = pkgs.fetchzip {
        url = "https://github.com/urbit/urbit/archive/0f94550b941dfe046d9dff4a541330bd084e8cd1.tar.gz";
        hash = "sha256-VDEAwDPNB85aPved38aDoNJFqbhJcF7bh7+jFxFAEf4=";
      };

      urbitMcpTlonAppsSrc = pkgs.fetchzip {
        url = "https://github.com/tloncorp/tlon-apps/archive/9f0c94771e4773567a2f55a727ffa31b0f6e8e9f.tar.gz";
        hash = "sha256-VhdQTrzBUp1/xk0AkAII3kHKifZ+kl+JbRoe06zoCh8=";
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
        ./modules/features/baloo-portal-compat.nix
        ./modules/features/streamdeck.nix
        ./modules/features/hyprland.nix
        ./modules/features/nix-alias-browser.nix
        ./modules/features/sekka.nix

        {
          features.streamdeck.enable = true;
          features.sekka.enable = true;
          modules.features.nixAliasBrowser.enable = true;

          modules.features.nix-gc = {
            retention = {
              generations = lib.mkForce 8;
              age = lib.mkForce "30 days";
            };
          };

          home-manager.sharedModules = [
            plasma-manager.homeModules.plasma-manager
          ];

          home-manager.users.aljam.programs.plasma.enable = true;

          environment.systemPackages = [
            inputs.jonabron.packages.x86_64-linux.lookinglass
          ];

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

      # Guard shared by every deploy app: refuse to continue unless the working
      # tree is clean and HEAD is the tip of origin/main, run the flake checks,
      # and resolve the target hosts into `hosts` (default: all deploy hosts).
      deployPreflight = ''
        set -euo pipefail

        deployKey="''${NIXLAB_DEPLOY_KEY:-$HOME/.ssh/nixlab_deploy}"
        known_hosts=(${lib.concatStringsSep " " deployHosts})

        if [[ -n "$(git status --porcelain)" ]]; then
          echo "Refusing to deploy: Git working tree is dirty." >&2
          echo "Commit or stash changes, then retry." >&2
          exit 1
        fi

        rev="$(git rev-parse HEAD)"

        if [[ ! "$rev" =~ ^[0-9a-f]{40}$ ]]; then
          echo "Refusing to deploy: unable to resolve a full commit SHA." >&2
          echo "Commit or stash changes, then retry." >&2
          exit 1
        fi

        git fetch --quiet origin
        if [[ "$rev" != "$(git rev-parse origin/main)" ]]; then
          echo "Refusing to deploy: HEAD ($rev) is not the tip of origin/main" >&2
          exit 1
        fi

        echo "==> Running flake checks"
        nix --extra-experimental-features 'nix-command flakes' flake check --show-trace

        hosts=("$@")
        if (( ''${#hosts[@]} == 0 )); then
          hosts=("''${known_hosts[@]}")
        fi
      '';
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

        # Build-only package for gwbtc/urbit-mcp. It produces the desk payload;
        # deploying it into a live Urbit pier remains a deliberate manual step.
        urbit-mcp = pkgs.stdenv.mkDerivation {
          pname = "urbit-mcp";
          version = "unstable-2026-12-09";

          src = inputs.urbit-mcp;

          nativeBuildInputs = with pkgs; [
            git
            zig_0_15
          ];

          dontConfigure = true;

          buildPhase = ''
            runHook preBuild
            export ZIG_GLOBAL_CACHE_DIR=$TMPDIR/zig-global-cache
            export ZIG_LOCAL_CACHE_DIR=$TMPDIR/zig-local-cache

            # build.zig looks for each import at
            # $ZIG_GLOBAL_CACHE_DIR/desk-deps/files/<sha256(url,commit,path)>
            # and only runs `git` when it is missing. Pre-seed every file from
            # the pinned Nix sources so no network access is needed.
            depFiles="$ZIG_GLOBAL_CACHE_DIR/desk-deps/files"
            mkdir -p "$depFiles"

            while read -r key path; do
              install -Dm644 "${urbitMcpUrbitSrc}/$path" "$depFiles/$key"
            done <<'EOF'
            e9fdd805594e17c42debddd5b30021d6287e461ea5ef9d37f4c7761dc4f04fe4 pkg/arvo/lib/pretty-file.hoon
            506e32853343cf82ef8b4aac0e7ac6a1e54df219fecb05f3af9c38981967a447 pkg/base-dev/lib/dbug.hoon
            954b9259020a8fba8e4829219052cb3e0c7e4c56cad23a6f9bdee19cbf5cab8f pkg/base-dev/lib/default-agent.hoon
            b475289ee3f2cb2e7c496ba1c96dcbb0b9fb078141cd7e89181a3b44be0cf73c pkg/base-dev/lib/server.hoon
            367e62ad033bf10bd1b2eb0b43a339f8baf9ded9fd5eda10f43a853d6dd24dfc pkg/base-dev/lib/skeleton.hoon
            8d2fc7f94899aaed77bf8888c67d7968c7df295ecda9bc019e035219c59db604 pkg/base-dev/lib/sole.hoon
            e97f644644a5429f97d89d6150636a2f36894c316a730a4a7bc075481a048fe5 pkg/base-dev/lib/strand.hoon
            ed40eccc413d7e4b08b0b68338313d77b347bc8c98bd593eadcdbc5cca358c73 pkg/base-dev/lib/strandio.hoon
            d6467e5aa7c88376e0849bc97c9cd0c9661a8e6f39cb435343a4d5bcc10bbefc pkg/base-dev/lib/test.hoon
            3a07f1bd812655df62123366710f92765aab189947610be8dbf6210d0b94003c pkg/base-dev/lib/verb.hoon
            2ba16ff7ad0c164a9d746990782dcb1eefe362f7e0422ecbe5a4a6a6f960f9e0 pkg/base-dev/mar/bill.hoon
            14d7a0ba98ea414ec5968be6e9b353521cb24dfc3234a5483a632085fc7e0abb pkg/base-dev/mar/hoon.hoon
            83174c2a2bdf3e2ffa6c2c3f108a34e73ae185a3c5dcd009bef236c944f86401 pkg/base-dev/mar/json.hoon
            2e6be828ebaa05e74efcc96c791ae44d9f94262a31ba9c6f5a5afe0588de6055 pkg/base-dev/mar/kelvin.hoon
            559c07e5f504c89c40d9a7402a59dfe08210c046ce27e0f45258d801ae06c1a6 pkg/base-dev/mar/mime.hoon
            53f64474c348bb57417b02b7eda47810c431ebfa0679b430ad0cf8e0194eb10c pkg/base-dev/mar/noun.hoon
            11e67d2fed4ffb771b912d58c832fb498e52d6bff321c9fce0157cbf1f2a45df pkg/base-dev/mar/ship.hoon
            1a19dac60d857a1d8c7804b837eb85d392b89f3427be1d54dc8fdd86521fe064 pkg/base-dev/mar/sole/action.hoon
            e84792f3c03529628d5e4b0263f1294994ef9d0612d5babe4195b78e381c3399 pkg/base-dev/mar/sole/effect.hoon
            d910deaaa54b7157862892ae35483f009eaa0420d431375eec8712a7f50d741c pkg/base-dev/mar/txt.hoon
            a0a433948c36733ff503ed6f66307028650ce984c8b35455ca1b067514aeaaac pkg/base-dev/sur/sole.hoon
            733d8f854ea030a0b6dab56ccd81822b9cab003f13ee3a3e74a14f0fc7f226a3 pkg/base-dev/sur/aquarium.hoon
            25b64196c3d99a389f907680d8bf5b10cbfb4455defcabd8a80f625cb07c1eee pkg/base-dev/sur/spider.hoon
            7e65d16b06088e9b3d2ee112e01b7a692d87f3222390790603469d1bcef7062a pkg/base-dev/sur/verb.hoon
            EOF

            install -Dm644 \
              "${urbitMcpTlonAppsSrc}/desk/lib/test-agent.hoon" \
              "$depFiles/ccfd72f4c2f35790777b1242afe056600c158c24cf7d542ee1894251178d7223"

            zig build
            runHook postBuild
          '';

          installPhase = ''
            runHook preInstall
            mkdir -p $out/share/urbit-mcp
            cp -r zig-out/. $out/share/urbit-mcp/
            runHook postInstall
          '';

          meta = with lib; {
            description = "General-purpose Model Context Protocol interface for Urbit";
            homepage = "https://github.com/gwbtc/urbit-mcp";
            license = licenses.mit;
            platforms = platforms.linux;
          };
        };
      };

      apps.${system} = {
        deploy = {
          type = "app";
          meta.description = "Deploy a pushed revision of this flake to one or more hosts.";
          program = "${pkgs.writeShellScript "deploy-all" ''
            ${deployPreflight}
            for host in "''${hosts[@]}"; do
              echo "==> Deploying ''${host} @ ''${rev}"
              ssh -i "$deployKey" -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=10 "deploy@''${host}" "deploy-rebuild switch ''${rev}"
            done
          ''}";
        };

        deploy-plan = {
          type = "app";
          meta.description = "Validate and print the hosts that deploy would target without connecting or switching.";
          program = "${pkgs.writeShellScript "deploy-plan" ''
            ${deployPreflight}
            echo "==> Deployment plan"
            echo "Revision: ''${rev}"
            echo "Hosts:"
            for host in "''${hosts[@]}"; do
              echo "  - $host"
            done
            echo "No hosts were connected to or switched."
          ''}";
        };
      };

      checks.${system} = {
        nix-gc-policy = pkgs.testers.runNixOSTest ./tests/nix-gc-policy.nix;

        tailscale-health = pkgs.testers.runNixOSTest ./tests/tailscale-health.nix;

        host-baseline = pkgs.testers.runNixOSTest ./tests/host-baseline.nix;

        deployment-freshness = pkgs.testers.runNixOSTest ./tests/deployment-freshness.nix;

        alert-routing = import ./tests/alert-routing.nix {
          pkgs = pkgs;
          hosts = self.nixosConfigurations;
        };

        power-profiles = import ./tests/power-profiles.nix {
          pkgs = pkgs;
          hosts = self.nixosConfigurations;
        };

        secure-boot = import ./tests/secure-boot.nix {
          pkgs = pkgs;
          hosts = self.nixosConfigurations;
        };

        disk-health = import ./tests/disk-health.nix {
          pkgs = pkgs;
          hosts = self.nixosConfigurations;
        };

        backup-assurance = import ./tests/backup-assurance.nix {
          pkgs = pkgs;
          hosts = self.nixosConfigurations;
        };

        restic-replication = import ./tests/restic-replication.nix {
          pkgs = pkgs;
          hosts = self.nixosConfigurations;
        };

        nftables-input-rules = import ./tests/nftables-input-rules.nix {
          pkgs = pkgs;
          hosts = self.nixosConfigurations;
        };

        loki-firewall-rule = import ./tests/loki-firewall-rule.nix {
          pkgs = pkgs;
          hosts = self.nixosConfigurations;
        };

        service-exposure = import ./tests/service-exposure.nix {
          pkgs = pkgs;
          hosts = self.nixosConfigurations;
        };

        public-service-hardening = import ./tests/public-service-hardening.nix {
          pkgs = pkgs;
          hosts = self.nixosConfigurations;
        };

        public-endpoint-inventory = import ./tests/public-endpoint-inventory.nix {
          pkgs = pkgs;
          hosts = self.nixosConfigurations;
        };

        public-service-recovery-drill = import ./tests/public-service-recovery-drill.nix {
          pkgs = pkgs;
        };

        monitoring-coverage = import ./tests/monitoring-coverage.nix {
          pkgs = pkgs;
          hosts = self.nixosConfigurations;
        };

        monitoring-health = import ./tests/runtime-isolation.nix {
          pkgs = pkgs;
          test = "monitoring-health";
        };

        nix-gc-observability = pkgs.testers.runNixOSTest ./tests/nix-gc-observability.nix;

        tailscale-observability = import ./tests/tailscale-observability.nix {
          inherit pkgs;
        };

        postgresql-auth = import ./tests/runtime-isolation.nix {
          pkgs = pkgs;
          test = "postgresql-auth";
        };

        servarr-media-access = pkgs.testers.runNixOSTest ./tests/servarr-media-access.nix;

        host-rebuild-recovery-drill = import ./tests/host-rebuild-recovery-drill.nix {
          pkgs = pkgs;
        };

        loki-restore-drill = import ./tests/loki-restore-drill.nix {
          pkgs = pkgs;
        };

        alertmanager-restore-drill = import ./tests/alertmanager-restore-drill.nix {
          pkgs = pkgs;
        };

        prometheus-restore-drill = import ./tests/prometheus-restore-drill.nix {
          pkgs = pkgs;
        };

        grafana-restore-drill = import ./tests/grafana-restore-drill.nix {
          pkgs = pkgs;
        };

        radio-restore-drill = import ./tests/radio-restore-drill.nix {
          pkgs = pkgs;
        };

        shoko-restore-drill = import ./tests/shoko-restore-drill.nix {
          pkgs = pkgs;
        };

        jellyseerr-restore-drill = import ./tests/jellyseerr-restore-drill.nix {
          pkgs = pkgs;
        };

        prowlarr-restore-drill = import ./tests/prowlarr-restore-drill.nix {
          pkgs = pkgs;
        };

        bazarr-restore-drill = import ./tests/bazarr-restore-drill.nix {
          pkgs = pkgs;
        };

        lidarr-restore-drill = import ./tests/lidarr-restore-drill.nix {
          pkgs = pkgs;
        };

        sonarr-radarr-restore-drill = import ./tests/sonarr-radarr-restore-drill.nix {
          pkgs = pkgs;
        };

        qbittorrent-restore-drill = import ./tests/qbittorrent-restore-drill.nix {
          pkgs = pkgs;
        };

        jellyfin-restore-drill = import ./tests/jellyfin-restore-drill.nix {
          pkgs = pkgs;
        };

        homepage-restore-drill = import ./tests/homepage-restore-drill.nix {
          pkgs = pkgs;
        };

        postgresql-database-isolation = import ./tests/postgresql-database-isolation.nix {
          pkgs = pkgs;
        };

        postgresql-restore-drill = import ./tests/postgresql-restore-drill.nix {
          pkgs = pkgs;
        };

        matrix-restore-drill = import ./tests/matrix-restore-drill.nix {
          pkgs = pkgs;
        };

        vaultwarden-restore-drill = import ./tests/vaultwarden-restore-drill.nix {
          pkgs = pkgs;
        };

        peertube-restore-drill = import ./tests/peertube-restore-drill.nix {
          pkgs = pkgs;
        };

        alert-delivery = import ./tests/alert-delivery.nix {
          pkgs = pkgs;
        };

        deploy-behavior = import ./tests/deploy-behavior.nix {
          pkgs = pkgs;
          deployScript = self.apps.${system}.deploy.program;
          deployPlanScript = self.apps.${system}.deploy-plan.program;
          inherit deployHosts;
        };

        sops-recovery = import ./tests/sops-recovery.nix {
          lib = nixpkgs.lib;
          pkgs = pkgs;
        };

        drift-detection = pkgs.testers.runNixOSTest ./tests/drift-detection.nix;

        storage-capacity = pkgs.testers.runNixOSTest ./tests/storage-capacity.nix;
      };

      nixosConfigurations = hostConfigurations;
    };
}
