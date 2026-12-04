#!/usr/bin/env python3
"""Enable the Derezzed sticker picker for all users on a Synapse homeserver.

Reads each user's existing m.widgets account data, appends the stickerpicker
widget if missing, and writes it back via the Synapse admin API. Idempotent.

Usage:
    MATRIX_TOKEN=... python3 scripts/enable-stickerpicker.py [--dry-run]
    MATRIX_TOKEN_FILE=/path/to/token python3 scripts/enable-stickerpicker.py [--dry-run]

Token is read from MATRIX_TOKEN env var, MATRIX_TOKEN_FILE env var, or
~/.config/matrix/token.
"""

import argparse
import json
import os
import sys
import urllib.request

# Synapse's local listener (LAN IP, not exposed via public proxy).
ADMIN_API = "http://192.168.1.2:8008/_synapse/admin"
WIDGET_URL = "https://stickers.derezzed.info/picker.html"
WIDGET_ID = "stickerpicker"


def token():
    tok = os.environ.get("MATRIX_TOKEN")
    if tok:
        return tok
    token_file = os.environ.get("MATRIX_TOKEN_FILE")
    if token_file and os.path.exists(token_file):
        with open(token_file) as f:
            return f.read().strip()
    path = os.path.expanduser("~/.config/matrix/token")
    if os.path.exists(path):
        with open(path) as f:
            return f.read().strip()
    sys.exit("No MATRIX_TOKEN, MATRIX_TOKEN_FILE, or ~/.config/matrix/token found")


def request(method, path, data=None, tok=None):
    url = f"{ADMIN_API}{path}"
    req = urllib.request.Request(url, method=method)
    req.add_header("Authorization", f"Bearer {tok}")
    req.add_header(
        "User-Agent", "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36"
    )
    body = None
    if data is not None:
        body = json.dumps(data).encode()
        req.add_header("Content-Type", "application/json")
    with urllib.request.urlopen(req, body) as resp:
        return json.loads(resp.read())


def list_users(tok):
    users = []
    next_token = None
    while True:
        path = "/v2/users?deactivated=false"
        if next_token:
            path += f"&from={next_token}"
        resp = request("GET", path, tok=tok)
        users.extend(resp.get("users", []))
        next_token = resp.get("next_token")
        if not next_token:
            break
    return [u["name"] for u in users if not u.get("deactivated")]


def sticker_widget():
    return {
        "content": {
            "type": "m.stickerpicker",
            "url": WIDGET_URL,
            "name": "Stickerpicker",
            "data": {},
        },
        "sender": None,
        "state_key": WIDGET_ID,
        "type": "m.widget",
        "id": WIDGET_ID,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--dry-run", action="store_true", help="Preview changes without writing"
    )
    args = parser.parse_args()

    tok = token()
    users = list_users(tok)
    print(f"Found {len(users)} users")

    widget = sticker_widget()
    changed = 0
    for user in users:
        try:
            resp = request("GET", f"/v1/users/{user}/accountdata", tok=tok)
        except urllib.error.HTTPError as e:
            print(f"  skip {user}: cannot read account data ({e.code})")
            continue

        widgets = (
            resp.get("account_data", {}).get("global", {}).get("m.widgets", {})
        )
        content = widgets.get("content", {})
        existing = content.get("widgets", {})

        if WIDGET_ID in existing:
            print(f"  ok   {user}: stickerpicker already present")
            continue

        existing[WIDGET_ID] = widget
        content["widgets"] = existing
        widgets["content"] = content

        if args.dry_run:
            print(f"  would add {user}")
        else:
            request(
                "PUT",
                f"/v1/users/{user}/account_data/m.widgets",
                data=widgets,
                tok=tok,
            )
            print(f"  added {user}")
        changed += 1

    print(f"\n{'Would update' if args.dry_run else 'Updated'} {changed} user(s)")


if __name__ == "__main__":
    main()
