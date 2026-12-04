#!/usr/bin/env python3
"""Auto-generate mxc URIs for stickers.

Uploads any new or changed sticker files to the Matrix media repo and
updates hosts/r730xd/stickers/mxc-map.json (filename -> {mxc, sha256}).
Already-uploaded, unchanged files are skipped, so it is safe to re-run.

Usage:
  python3 scripts/upload-stickers.py [--push]

Token resolution order:
  1. MATRIX_TOKEN env var
  2. ~/.config/matrix/token (first line)

With --push, commits and pushes the updated mxc-map.json.
"""
import argparse
import glob
import hashlib
import json
import mimetypes
import os
import subprocess
import sys

import requests

HOMESERVER = os.environ.get("MATRIX_HOMESERVER", "https://matrix.derezzed.info")
MAP_PATH = "hosts/r730xd/stickers/mxc-map.json"
SKIP = {"index.json", "mxc-map.json", "picker.html"}


def get_token():
    token = os.environ.get("MATRIX_TOKEN")
    if token:
        return token.strip()
    token_file = os.path.expanduser("~/.config/matrix/token")
    if os.path.exists(token_file):
        with open(token_file) as f:
            return f.readline().strip()
    sys.exit("Set MATRIX_TOKEN or create ~/.config/matrix/token")


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--push", action="store_true", help="commit and push the updated map")
    args = parser.parse_args()

    token = get_token()
    existing = {}
    if os.path.exists(MAP_PATH):
        with open(MAP_PATH) as f:
            existing = json.load(f)

    changed = False
    for path in sorted(glob.glob("hosts/r730xd/stickers/*")):
        name = os.path.basename(path)
        if name in SKIP or name.startswith("."):
            continue
        with open(path, "rb") as f:
            data = f.read()
        digest = sha256(data)
        entry = existing.get(name)
        if entry and entry.get("sha256") == digest:
            continue
        mime = mimetypes.guess_type(path)[0] or "application/octet-stream"
        r = requests.post(
            f"{HOMESERVER}/_matrix/media/v3/upload?filename={name}",
            headers={"Authorization": f"Bearer {token}", "Content-Type": mime},
            data=data,
        )
        r.raise_for_status()
        uri = r.json()["content_uri"]
        existing[name] = {"mxc": uri, "sha256": digest}
        changed = True
        print(f"{name} -> {uri}")

    if not changed:
        print("No new or changed stickers; map is up to date.")
        return

    with open(MAP_PATH, "w") as f:
        json.dump(existing, f, indent=2, sort_keys=True)
        f.write("\n")
    print(f"Updated {MAP_PATH}")

    if args.push:
        subprocess.run(["git", "add", MAP_PATH], check=True)
        subprocess.run(["git", "commit", "-m", "Update sticker mxc map"], check=True)
        subprocess.run(["git", "push"], check=True)
        print("Committed and pushed mxc-map.json")


if __name__ == "__main__":
    main()
