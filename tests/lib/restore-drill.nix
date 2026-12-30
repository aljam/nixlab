# Shared wrapper for restore-drill NixOS tests. Each drill still owns its
# node configuration and test script.
{ pkgs }:

{
  name,
  nodes,
  testScript,
}:

pkgs.testers.nixosTest {
  inherit name nodes testScript;
}
