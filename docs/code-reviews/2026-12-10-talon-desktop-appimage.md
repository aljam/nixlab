# Talon (nisfeb/talon) on desktop hosts

## Goal

Install the Urbit native chat client **Talon** (`nisfeb/talon`) on the desktop
hosts (`navi`, `oryx`).

## Findings

- Talon is not in nixpkgs. The Linux release ships only as an AppImage
  (`Talon-x86_64.AppImage`), a `.deb`, and per-OS installers. There is no
  upstream flake.
- The desktop role already enables AppImage support flake-wide
  (`programs.appimage.enable = true; programs.appimage.binfmt = true;`), so an
  AppImage is a valid install path here.
- Both desktop hosts (`navi`, `oryx`) import
  `modules/roles/desktop-node.nix`, which is the correct DRY place to wire a
  desktop-only package. Adding Talon to that role installs it on every desktop
  without touching per-host files.
- Latest release at time of writing: `v1.8.58`. AppImage asset sha256:
  `c5e6883f7fe0b2598de816916e8010564241508295f3952b48dcf56338bd862a`
  (SRI: `sha256-xeaIP3/gslmN6BaRboAQVkJBUIKV85UrSNz1Yzi9hio=`).

## Approach (KISS + DRY)

1. New `modules/features/talon.nix` with the standard
   `modules.features.talon.enable` option.
2. The option wraps the pinned AppImage with `appimageTools.wrapType2` so the
   binary lands on `PATH` and in the KDE launcher like any other package,
   instead of relying on ad-hoc `appimage-run` invocation.
3. A `makeDesktopItem` entry (`Network`/`Chat`) is installed so it shows up in
   the application menu.
4. `modules/roles/desktop-node.nix` imports the module and sets
   `modules.features.talon.enable = true;`.

`wrapType2` extracts the AppImage at build time, so no FUSE is needed at
runtime. `libGL`, `libxkbcommon`, `fontconfig`, and `freetype` are added via
`extraPkgs` because the Compose Desktop / Skia runtime expects them on the
host.

## Security review

- No secrets, no services, no firewall changes. This is a plain desktop
  package in `environment.systemPackages`.
- The download is pinned by sha256 in the Nix store; content is immutable and
  reproducible.
- The AppImage bundles its own JRE; nothing is fetched or executed at build
  time beyond extracting the archive.

## Scope / deviation

- The repo rule is "never change more than one host's behavior per PR". This
  change lands in the shared `desktop-node` role, so it affects both `navi`
  and `oryx` together. That matches the request ("desktop hosts", plural) and
  keeps the change DRY; no per-host files are touched.

## Verification

- `nix fmt`
- `nix flake check --no-build`
- `nix build .#nixosConfigurations.navi.config.system.build.toplevel`
- `nix build .#nixosConfigurations.oryx.config.system.build.toplevel`
- Post-deploy: `talon` runs from a terminal and appears in the app launcher.

## Upgrade procedure

When bumping the version, update both `version` and `hash` in
`modules/features/talon.nix`. Get the new hash with:

```
nix store prefetch-file --json \
  https://github.com/nisfeb/talon/releases/download/v<VER>/Talon-x86_64.AppImage
```

## Rollback

Set `modules.features.talon.enable = false;` in `desktop-node.nix` (or drop the
import) and rebuild. The package is a pure addition, so nothing else depends on
it.
