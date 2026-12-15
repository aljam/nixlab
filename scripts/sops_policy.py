#!/usr/bin/env python3
"""Read the repository's SOPS host policy from the Nix module.

The Nix allowlist in ``modules/features/sops.nix`` is the source of truth for
which hosts may decrypt each secret file. This script exposes that policy to
the Python checks without keeping a second copy in sync by hand.
"""

from __future__ import annotations

import argparse
import json
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parents[1]
SOPS_MODULE = ROOT / "modules" / "features" / "sops.nix"
OPERATOR = "aljam"


def load_policy() -> dict[str, set[str]]:
    text = SOPS_MODULE.read_text(encoding="utf-8")
    pattern = re.compile(
        r'"(?P<path>secrets/[A-Za-z0-9_./-]+\.yaml)"\s*=\s*\['
        r"(?P<hosts>.*?)"
        r"\];",
        re.DOTALL,
    )

    policy: dict[str, set[str]] = {}

    for match in pattern.finditer(text):
        hosts = set(re.findall(r'"([A-Za-z0-9_-]+)"', match.group("hosts")))
        policy[match.group("path")] = hosts | {OPERATOR}

    if not policy:
        raise SystemExit(f"error: no SOPS policy entries found in {SOPS_MODULE}")

    return policy


POLICY = load_policy()


def files_for_host(host: str) -> list[str]:
    return sorted(path for path, recipients in POLICY.items() if host in recipients)


def hosts() -> list[str]:
    return sorted({recipient for recipients in POLICY.values() for recipient in recipients})


def recipient_for_host(host: str) -> str:
    if host not in hosts():
        raise ValueError(f"unknown SOPS recipient: {host}")
    return host


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--host", help="Show secret files allowed for this host")
    parser.add_argument("--files", action="store_true", help="Print allowed files, one per line")
    parser.add_argument("--recipient", action="store_true", help="Print the canonical SOPS recipient alias for HOST")
    parser.add_argument("--hosts", action="store_true", help="Print all known SOPS recipient aliases, one per line")
    parser.add_argument("--json", action="store_true", help="Print the full policy as JSON")
    args = parser.parse_args()

    if args.json:
        print(json.dumps({path: sorted(recipients) for path, recipients in POLICY.items()}, indent=2))
        return

    if args.hosts:
        for host in hosts():
            print(host)
        return

    if not args.host:
        parser.error("--files or --recipient requires --host HOST")

    if args.recipient:
        try:
            print(recipient_for_host(args.host))
        except ValueError as exc:
            parser.error(str(exc))
        return

    if not args.files:
        parser.error("--files requires --host HOST")

    try:
        recipient_for_host(args.host)
    except ValueError as exc:
        parser.error(str(exc))

    for path in files_for_host(args.host):
        print(path)


if __name__ == "__main__":
    main()
