# urbit-mcp

`urbit-mcp` is a source-only flake input that provides a general-purpose MCP interface for an Urbit ship.

The upstream repository does not publish a Nix flake output, so `nixlab` pins its source with `flake = false` and builds it with the `urbit-mcp` package.

## Build

```bash
nix build .#urbit-mcp
```

The result contains the built desk payload under:

```text
result/share/urbit-mcp/
```

## Deploy to a ship

Deployment is intentionally manual. Do not have `nixos-rebuild` write directly into a live Urbit pier.

For the `hasdun-sartec` ship on `r730xd`:

1. In the ship Dojo, create and mount the desk:

   ```hoon
   |new-desk %mcp
   |mount %mcp
   ```

2. Sync the built payload into the mounted desk:

   ```bash
   result="$(nix build --print-out-paths .#urbit-mcp)"
   sudo rsync -a --delete \
     "$result/share/urbit-mcp/" \
     /var/lib/urbit/hasdun-sartec/mcp/
   ```

   Ensure the destination remains owned by `urbit:urbit`.

3. Commit and install the desk in the ship Dojo:

   ```hoon
   |commit %mcp
   |install our %mcp
   ```

## MCP endpoint

After installation, obtain a ship web-login code in the Dojo with:

```hoon
+code
```

Authenticate against the ship HTTP endpoint and use the returned `urbauth-~<ship>` cookie in the MCP client. Keep the endpoint and cookie private; the MCP server is self-modifying and can add tools, prompts, and resources.
