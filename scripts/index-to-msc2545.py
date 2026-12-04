#!/usr/bin/env python3
"""Convert a maunium-style sticker index.json into an MSC2545 image pack
and publish it as room state (stable + legacy event types)."""
import argparse, json, os, re, sys, urllib.parse, urllib.request

MIME = {"gif": "image/gif", "png": "image/png", "jpg": "image/jpeg",
        "jpeg": "image/jpeg", "webp": "image/webp"}
# Stable type first, legacy type second (older Element builds read the legacy one).
PACK_TYPES = ["m.room.image_pack", "im.ponies.room_emotes"]
ROOMS_TYPES = ["m.image_pack.rooms", "im.ponies.emote_rooms"]


def load(src):
    if src.startswith(("http://", "https://")):
        req = urllib.request.Request(
            src,
            headers={
                "User-Agent": (
                    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
                    "(KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36"
                )
            },
        )
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.load(r)
    with open(src) as f:
        return json.load(f)


def shortcode(s):
    return re.sub(r"[^a-z0-9_]+", "_", s.lower()).strip("_") or "sticker"


def extract_mxc(url):
    if isinstance(url, str):
        return url
    if isinstance(url, dict):
        return url.get("mxc") or url.get("url")
    return None


def convert(index, usage):
    images, skipped = {}, []
    for s in index["stickers"]:
        url = extract_mxc(s.get("url") or s.get("mxc"))
        if not isinstance(url, str) or not url.startswith("mxc://"):
            skipped.append(s.get("id", "?"))
            continue
        ext = (s.get("display") or s.get("id") or "").rsplit(".", 1)[-1].lower()
        code = shortcode(s["id"])
        images[code] = {
            "url": url,
            "body": s.get("title", code),
            "info": {"mimetype": MIME.get(ext, "image/png")},
        }
    pack = {
        "pack": {
            "display_name": index.get("title", "Stickers"),
            "usage": usage,
        },
        "images": images,
    }
    return pack, skipped


def put(hs, token, path, body):
    req = urllib.request.Request(
        f"{hs.rstrip('/')}/_matrix/client/v3/{path}",
        data=json.dumps(body).encode(),
        method="PUT",
        headers={
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
            "User-Agent": (
                "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
                "(KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36"
            ),
        },
    )
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.load(r)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--index", default="https://stickers.derezzed.info/index.json")
    p.add_argument("--homeserver", default="https://matrix.derezzed.info")
    p.add_argument("--room-id", help="room that will hold the pack")
    p.add_argument("--user-id", help="your MXID; also writes the account-data link")
    p.add_argument("--state-key", default="")
    p.add_argument("--usage", default="sticker", help="comma list: sticker,emoticon")
    p.add_argument("--dry-run", action="store_true")
    a = p.parse_args()

    pack, skipped = convert(load(a.index), a.usage.split(","))
    if skipped:
        print(f"WARNING: skipped non-mxc stickers: {', '.join(skipped)}", file=sys.stderr)
    print(f"{len(pack['images'])} stickers converted", file=sys.stderr)

    if a.dry_run or not a.room_id:
        print(json.dumps(pack, indent=2))
        return

    token = os.environ["MATRIX_TOKEN"]
    room = urllib.parse.quote(a.room_id, safe="")
    key = urllib.parse.quote(a.state_key, safe="")
    for etype in PACK_TYPES:
        path = f"rooms/{room}/state/{etype}" + (f"/{key}" if key else "")
        print(etype, put(a.homeserver, token, path, pack))

    if a.user_id:
        uid = urllib.parse.quote(a.user_id, safe="")
        link = {"rooms": {a.room_id: {a.state_key: {}}}}
        for etype in ROOMS_TYPES:
            print(etype, put(a.homeserver, token,
                             f"user/{uid}/account_data/{etype}", link))


if __name__ == "__main__":
    main()
