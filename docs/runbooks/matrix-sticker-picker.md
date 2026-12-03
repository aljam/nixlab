# Matrix sticker picker

This runbook describes the self-hosted Maunium-compatible sticker picker for
`matrix.derezzed.info`.

## Service

The picker is hosted on `r730xd` and exposed at:

```text
https://stickers.derezzed.info/stickerpicker/
```

It serves sticker packs locally through the `maunium-stickerpicker-nix`
module. It does not upload stickers to Synapse or depend on remote Matrix
media servers.

## Adding custom stickers

1. Copy images into:

   ```text
   hosts/r730xd/stickers/
   ```

2. Commit and push the images.

3. Rebuild `r730xd`.

Every image in that directory is automatically included in the `custom` pack.

## Enable the Element widget

In Element Web or Desktop:

1. Enter `/devtools` in any chat.
2. Select **Other -> Explore account data**.
3. If `m.widgets` does not exist, choose **Send custom account data event**.
4. Use event type `m.widgets`.
5. Set the following content:

```json
{
  "stickerpicker": {
    "content": {
      "type": "m.stickerpicker",
      "url": "https://stickers.derezzed.info/stickerpicker/?theme=$theme",
      "name": "Stickerpicker",
      "creatorUserId": "@aljam:matrix.derezzed.info",
      "data": {}
    },
    "sender": "@aljam:matrix.derezzed.info",
    "state_key": "stickerpicker",
    "type": "m.widget",
    "id": "stickerpicker"
  }
}
```

6. Reload Element.

## Security

- Do not commit Matrix access tokens or Telethon session files.
- The picker serves static assets and pack metadata; it does not require
  privileged access to Synapse.
- The upstream module serves sticker media through its own mock Matrix media
  endpoints, avoiding dependency on remote homeserver media availability.
