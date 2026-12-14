#!/usr/bin/env python3
"""Single source of truth for the repository's SOPS recipient policy."""

from __future__ import annotations

import argparse
import json

POLICY = {
    "secrets/common.yaml": {"aljam", "navi", "oryx", "r730", "r730xd", "r820"},
    "secrets/backups.yaml": {"aljam", "navi", "oryx", "r730xd", "r820"},
    "secrets/nas.yaml": {"aljam", "navi", "oryx"},
    "secrets/matrix.yaml": {"aljam", "r730xd", "r820"},
    "secrets/vaultwarden.yaml": {"aljam", "r730xd", "r820"},
    "secrets/monitoring.yaml": {"aljam", "r730", "r730xd", "r820"},
    "secrets/media.yaml": {"aljam", "r730xd"},
    "secrets/acme.yaml": {"aljam", "r820"},
    "secrets/radio.yaml": {"aljam", "r730xd"},
    "secrets/homepage.yaml": {"aljam", "r730xd"},
    "secrets/peertube.yaml": {"aljam", "r730xd"},
    "secrets/forgejo.yaml": {"aljam", "r820"},
    "secrets/kanidm.yaml": {"aljam", "r820"},
    "secrets/grafana-oidc.yaml": {"aljam", "r730xd", "r820"},
    "secrets/ups.yaml": {"aljam", "r730", "r730xd", "r820"},
}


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
