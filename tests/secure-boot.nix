# Evaluation check: every host that enables Secure Boot gets a consistent boot
# stack. Runs on evaluation alone, no VM and no firmware.
{
  pkgs,
  hosts,
}:
let
  inherit (pkgs) lib;

  # Servers do not import the feature, so the option may not exist.
  enabledHosts = lib.filterAttrs (
    _: host:
    lib.attrByPath [
      "config"
      "modules"
      "features"
      "secureBoot"
      "enable"
    ] false host
  ) hosts;

  hostChecks =
    name:
    let
      cfg = hosts.${name}.config;
      lz = cfg.boot.lanzaboote;
    in
    [
      {
        ok = lz.enable;
        message = "${name}: Secure Boot is enabled but Lanzaboote is not.";
      }
      {
        ok = !cfg.boot.loader.grub.enable;
        message = "${name}: GRUB must be off when Lanzaboote installs the bootloader.";
      }
      {
        ok = !cfg.boot.loader.systemd-boot.enable;
        message = "${name}: systemd-boot must be off; Lanzaboote replaces it.";
      }
      {
        ok = !(lib.hasPrefix "/nix/store" (toString lz.pkiBundle));
        message = "${name}: the Secure Boot keys must not live in the Nix store.";
      }
      {
        ok = !(lib.hasPrefix "/nix/store" (toString lz.privateKeyFile));
        message = "${name}: the Secure Boot signing key must not live in the Nix store.";
      }
      {
        ok = lz.configurationLimit != null;
        message = "${name}: set a configuration limit so the ESP cannot fill up.";
      }
    ];

  failures = lib.concatMap (name: map (c: c.message) (lib.filter (c: !c.ok) (hostChecks name))) (
    builtins.attrNames enabledHosts
  );
in
assert lib.assertMsg (failures == [ ]) (lib.concatStringsSep "\n" failures);
pkgs.runCommand "secure-boot-config-check" { } ''
  ${lib.concatStringsSep "\n" (
    lib.mapAttrsToList (
      name: _: "echo '${name} enables Secure Boot with a consistent boot stack.'"
    ) enabledHosts
  )}
  touch $out
''
