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
Uses only the Python standard library (no requests dependency).
"""
import argparse
import glob
import hashlib
import json
import mimetypes
import os
import subprocess
import sys
import urllib.request

HOMESERVER = os.environ.get("MATRIX_HOMESERVER", "https://matrix.derezzed.info")
MAP_PATH = "hosts/r730xd/stickers/mxc-map.json"
SKIP = {"index.json", "mxc-map.json", "picker.html"}
USER_AGENT = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"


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


def upload(path, name, token):
    mime = mimetypes.guess_type(path)[0] or "application/octet-stream"
    with open(path, "rb") as f:
        data = f.read()
    url = f"{HOMESERVER}/_matrix/media/v3/upload?filename={name}"
    req = urllib.request.Request(
        url,
        data=data,
        method="POST",
        headers={
            "Authorization": f"Bearer {token}",
            "Content-Type": mime,
            "User-Agent": USER_AGENT,
        },
    )
    try:
        with urllib.request.urlopen(req) as resp:
            return json.load(resp)["content_uri"]
    except urllib.error.HTTPError as e:
        body = e.read().decode(errors="replace")
        print(f"Upload failed for {name}: HTTP {e.code}\n{body}", file=sys.stderr)
        raise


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
        uri = upload(path, name, token)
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
