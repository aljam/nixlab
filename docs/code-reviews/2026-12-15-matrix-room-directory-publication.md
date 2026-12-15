# Matrix room-directory publication denied

## Summary

Element returned a server error when publishing a room to the public directory.
`modules/features/matrix-synapse.nix` did not set
`room_list_publication_rules`, and Synapse changed the default from allow to
deny for non-admin users. The room was therefore never added to the directory.

## Evidence

- Synapse 1.126 release notes: the default `room_list_publication_rules` now
disallows publication by anyone except server admins.
- The upstream issue for the same Element error shows `403 - Not allowed to
  publish room` from `PUT /_matrix/client/v3/directory/list/room/...`.
- The same issue reports that a scoped rule still returned 403, while
  `user_id: '*'` worked.
- `modules/features/matrix-synapse.nix` on `main` has no
  `room_list_publication_rules` entry, so the deny-by-default applies.

## Findings

### F1. HIGH: room publication is denied by the Synapse default

Non-admin accounts cannot publish rooms because no allow rule exists. This is
the direct cause of the Element error.

Fix: add an explicit rule allowing publication. The initial scoped rule
(`@*:matrix.derezzed.info`) was loaded but still returned 403, matching the
upstream report. Use the documented wildcard publisher rule instead.

### F2. LOW: public registration widens who can publish

Registration is intentionally public with CAPTCHA and a rate limit. Any
account created through that flow can publish a room. If the directory starts
attracting spam, replace the wildcard with explicit publisher MXIDs and test
that the rule matches before deploying.

## Security review

- The rule only controls publication to this homeserver's room directory.
- No new ports, secrets, or services are exposed.
- CAPTCHA and the existing registration rate limit remain in place.
- No secret values are added to the repository or the derivation.

## Test plan

1. `nix build .#nixosConfigurations.r730xd.config.system.build.toplevel --no-link`.
2. Deploy to `r730xd` and restart `matrix-synapse`.
3. In Element, open the room, enable **Publish this room to the public
   directory**, and confirm it succeeds.
4. Check the Synapse journal for a successful
   `PUT /_matrix/client/v3/directory/list/room/...` instead of `403`.
5. Confirm the room appears in the public room directory.
