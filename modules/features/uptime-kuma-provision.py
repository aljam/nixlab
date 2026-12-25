#!/usr/bin/env python3
"""Idempotent Uptime Kuma SQLite reconcile.

Call --check while the daemon may be running (read-only). Call --apply
only after uptime-kuma.service is stopped. Never write kuma.db while
the daemon is running.
"""

from __future__ import annotations

import argparse
import json
import sqlite3
import sys
from typing import Any

MARKER_PREFIX = "nixlab:"
GROUP_PREFIX = "nixlab:group:"


def connect(db_path: str, readonly: bool) -> sqlite3.Connection:
    if readonly:
        conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True, timeout=5)
    else:
        conn = sqlite3.connect(db_path, timeout=5)
        conn.execute("PRAGMA foreign_keys = ON")
        conn.execute("PRAGMA busy_timeout = 5000")
    conn.row_factory = sqlite3.Row
    return conn


def table_columns(conn: sqlite3.Connection, table: str) -> set[str]:
    return {row["name"] for row in conn.execute(f"PRAGMA table_info({table})")}


def schema_ready(conn: sqlite3.Connection) -> bool:
    names = {
        row[0]
        for row in conn.execute(
            "SELECT name FROM sqlite_master WHERE type = 'table'"
        )
    }
    return {"setting", "user", "monitor"}.issubset(names)


def decode_setting(raw: Any) -> Any:
    if raw is None:
        return None
    if not isinstance(raw, str):
        return raw
    try:
        return json.loads(raw)
    except json.JSONDecodeError:
        return raw


def current_settings(conn: sqlite3.Connection) -> dict[str, Any]:
    rows = conn.execute("SELECT key, value FROM setting").fetchall()
    return {row["key"]: decode_setting(row["value"]) for row in rows}


def first_user_id(conn: sqlite3.Connection) -> int | None:
    row = conn.execute("SELECT id FROM user ORDER BY id LIMIT 1").fetchone()
    return None if row is None else int(row["id"])


def monitors_by_description(conn: sqlite3.Connection) -> dict[str, sqlite3.Row]:
    rows = conn.execute(
        "SELECT * FROM monitor WHERE description LIKE ?",
        (f"{MARKER_PREFIX}%",),
    ).fetchall()
    return {row["description"]: row for row in rows}


def accepted_json(codes: list[str]) -> str:
    return json.dumps(codes, separators=(",", ":"))


def desired_matches(conn: sqlite3.Connection, desired: dict[str, Any]) -> bool:
    if not schema_ready(conn):
        return False
    if first_user_id(conn) is None:
        return False

    settings = current_settings(conn)
    for key, value in desired["settings"].items():
        if settings.get(key) != value:
            return False

    existing = monitors_by_description(conn)
    group_ids: dict[str, int] = {}
    for group in desired["groups"]:
        marker = f"{GROUP_PREFIX}{group['id']}"
        row = existing.get(marker)
        if (
            row is None
            or row["name"] != group["name"]
            or row["type"] != "group"
            or int(row["active"] or 0) != 1
        ):
            return False
        group_ids[group["id"]] = int(row["id"])

    for monitor in desired["monitors"]:
        marker = f"{MARKER_PREFIX}{monitor['id']}"
        row = existing.get(marker)
        parent_id = group_ids[monitor["group"]]
        if (
            row is None
            or row["name"] != monitor["name"]
            or row["type"] != "http"
            or row["url"] != monitor["url"]
            or int(row["parent"] or 0) != parent_id
            or int(row["maxredirects"]) != int(monitor["maxRedirects"])
            or accepted_json(json.loads(row["accepted_statuscodes_json"]))
            != accepted_json(monitor["acceptedStatusCodes"])
            or int(row["active"] or 0) != 1
        ):
            return False
    return True


def upsert_setting(conn: sqlite3.Connection, key: str, value: Any) -> None:
    encoded = json.dumps(value)
    existing = conn.execute(
        "SELECT id FROM setting WHERE key = ?", (key,)
    ).fetchone()
    if existing is None:
        conn.execute(
            "INSERT INTO setting (key, value, type) VALUES (?, ?, ?)",
            (key, encoded, "general"),
        )
    else:
        conn.execute(
            "UPDATE setting SET value = ?, type = ? WHERE key = ?",
            (encoded, "general", key),
        )


def ensure_user(conn: sqlite3.Connection, password_hash: str) -> int:
    user_id = first_user_id(conn)
    if user_id is not None:
        return user_id
    columns = table_columns(conn, "user")
    fields = {"username": "admin", "password": password_hash}
    if "active" in columns:
        fields["active"] = 1
    names = ", ".join(fields)
    placeholders = ", ".join("?" for _ in fields)
    conn.execute(
        f"INSERT INTO user ({names}) VALUES ({placeholders})",
        tuple(fields.values()),
    )
    user_id = first_user_id(conn)
    if user_id is None:
        raise RuntimeError("failed to create the bootstrap Uptime Kuma user")
    return user_id


def upsert_monitor(
    conn: sqlite3.Connection,
    *,
    marker: str,
    values: dict[str, Any],
) -> int:
    columns = table_columns(conn, "monitor")
    filtered = {key: value for key, value in values.items() if key in columns}
    existing = conn.execute(
        "SELECT id FROM monitor WHERE description = ?", (marker,)
    ).fetchone()
    if existing is None:
        names = ", ".join(filtered)
        placeholders = ", ".join("?" for _ in filtered)
        cursor = conn.execute(
            f"INSERT INTO monitor ({names}) VALUES ({placeholders})",
            tuple(filtered.values()),
        )
        return int(cursor.lastrowid)
    assignments = ", ".join(f"{key} = ?" for key in filtered if key != "description")
    params = [filtered[key] for key in filtered if key != "description"]
    params.append(marker)
    conn.execute(
        f"UPDATE monitor SET {assignments} WHERE description = ?",
        params,
    )
    return int(existing["id"])


def apply(conn: sqlite3.Connection, desired: dict[str, Any], password_hash: str) -> None:
    if not schema_ready(conn):
        raise RuntimeError("kuma.db schema is not ready")

    user_id = ensure_user(conn, password_hash)
    for key, value in desired["settings"].items():
        upsert_setting(conn, key, value)

    group_ids: dict[str, int] = {}
    for group in desired["groups"]:
        marker = f"{GROUP_PREFIX}{group['id']}"
        group_ids[group["id"]] = upsert_monitor(
            conn,
            marker=marker,
            values={
                "name": group["name"],
                "description": marker,
                "type": "group",
                "user_id": user_id,
                "active": 1,
                "weight": group["weight"],
                "interval": 60,
                "parent": None,
            },
        )

    for monitor in desired["monitors"]:
        marker = f"{MARKER_PREFIX}{monitor['id']}"
        upsert_monitor(
            conn,
            marker=marker,
            values={
                "name": monitor["name"],
                "description": marker,
                "type": "http",
                "url": monitor["url"],
                "method": "GET",
                "user_id": user_id,
                "active": 1,
                "interval": 60,
                "retry_interval": 60,
                "maxretries": 1,
                "maxredirects": monitor["maxRedirects"],
                "accepted_statuscodes_json": accepted_json(monitor["acceptedStatusCodes"]),
                "parent": group_ids[monitor["group"]],
                "weight": monitor["weight"],
                "ignore_tls": 0,
                "expiry_notification": 1,
            },
        )

    conn.commit()
    conn.execute("PRAGMA wal_checkpoint(TRUNCATE)")


def load_desired(path: str) -> dict[str, Any]:
    with open(path, encoding="utf-8") as handle:
        desired = json.load(handle)
    for key in ("settings", "groups", "monitors"):
        if key not in desired:
            raise RuntimeError(f"desired config missing {key}")
    return desired


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--db", required=True)
    parser.add_argument("--desired", required=True)
    parser.add_argument("--password-hash-file")
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--check", action="store_true")
    mode.add_argument("--apply", action="store_true")
    args = parser.parse_args()

    desired = load_desired(args.desired)

    if args.check:
        try:
            conn = connect(args.db, readonly=True)
        except sqlite3.Error:
            return 1
        try:
            return 0 if desired_matches(conn, desired) else 1
        finally:
            conn.close()

    if not args.password_hash_file:
        raise SystemExit("--apply requires --password-hash-file")
    with open(args.password_hash_file, encoding="utf-8") as handle:
        password_hash = handle.read().strip()
    if not password_hash:
        raise SystemExit("password hash file is empty")

    conn = connect(args.db, readonly=False)
    try:
        apply(conn, desired, password_hash)
    finally:
        conn.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
