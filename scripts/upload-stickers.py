#!/usr/bin/env python3
"""Upload sticker files to the Matrix media repo and record their mxc URIs.

Usage:
  MATRIX_TOKEN=your_access_token python3 scripts/upload-stickers.py

Writes hosts/r730xd/stickers/mxc-map.json mapping filename -> mxc:// URI.
"""
import glob
import json
import mimetypes
import os
import sys

import requests

HOMESERVER = os.environ.get("MATRIX_HOMESERVER", "https://matrix.derezzed.info")
TOKEN = os.environ.get("MATRIX_TOKEN")
if not TOKEN:
    sys.exit("Set MATRIX_TOKEN to your Matrix access token.")

SKIP = {"index.json", "mxc-map.json", "picker.html"}
out = {}
for path in sorted(glob.glob("hosts/r730xd/stickers/*")):
    name = os.path.basename(path)
    if name in SKIP or name.startswith("."):
        continue
    mime = mimetypes.guess_type(path)[0] or "application/octet-stream"
    with open(path, "rb") as f:
        data = f.read()
    r = requests.post(
        f"{HOMESERVER}/_matrix/media/v3/upload?filename={name}",
        headers={"Authorization": f"Bearer {TOKEN}", "Content-Type": mime},
        data=data,
    )
    r.raise_for_status()
    uri = r.json()["content_uri"]
    out[name] = uri
    print(f"{name} -> {uri}")

with open("hosts/r730xd/stickers/mxc-map.json", "w") as f:
    json.dump(out, f, indent=2, sort_keys=True)
print(f"Wrote {len(out)} entries to hosts/r730xd/stickers/mxc-map.json")
