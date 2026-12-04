# Deployment

Nixlab deployments are revision-pinned and performed through flake apps.

## Plan a deployment

Preview the revision and hosts that would be deployed:

```bash
nix run .#deploy-plan
```

Plan one or more specific hosts:

```bash
nix run .#deploy-plan -- r820
nix run .#deploy-plan -- r730 r730xd
```

`deploy-plan` validates the repository and revision, runs `nix flake check`, and prints the target hosts. It does not connect to hosts or switch configurations.

## Deploy

Deploy the current `origin/main` revision to all configured deploy hosts:

```bash
nix run .#deploy
```

Deploy one or more specific hosts:

```bash
nix run .#deploy -- r820
nix run .#deploy -- r730 r730xd
```

The deploy app refuses a dirty working tree, requires a full commit SHA, verifies that `HEAD` matches `origin/main`, runs `nix flake check`, and then deploys the selected hosts.
