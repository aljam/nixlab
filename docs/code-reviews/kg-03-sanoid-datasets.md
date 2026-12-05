# KG-03: Host-configurable Sanoid datasets

## Finding

`modules/features/sanoid.nix` hard-coded `mediapool/media` and
`mediapool/root`. The `r730` host uses `r730pool`, so importing the module
did not provide useful snapshots there.

## Change

Add host options:

- `modules.features.sanoid.enable`
- `modules.features.sanoid.datasets`

The `datasets` option is passed directly to `services.sanoid.datasets`, so a
host can declare the datasets that actually exist on its ZFS pool.

Remove the hard-coded protected-dataset list. Replace it with an assertion
that every configured dataset uses the shared `storage` retention template.

## Host enablement

- `r730`: snapshot `r730pool/root`, `r730pool/nix`, and `r730pool/home`.
- `r730xd`: snapshot `mediapool/root` and `mediapool/media`.
- `r820`: no ZFS pool is declared in its configuration, so Sanoid remains
  disabled there.

## Risk

Low. The change preserves the same retention policy and makes snapshot targets
explicit per host. It removes snapshotting from hosts that do not have the
hard-coded `mediapool` datasets.

## Verification

- `nix flake check`
- Build r730 and r730xd
- Confirm `services.sanoid.datasets` contains only that host's datasets
- Confirm `r820` does not enable Sanoid
- After deployment, run `sanoid --takesnapshots` in a maintenance window and
  verify snapshots on both ZFS hosts
