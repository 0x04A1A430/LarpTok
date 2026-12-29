"""Read the latest validated LarpTok device reports from the admin API."""
import argparse
import http.client
import json
import os
import re
import sys
from datetime import datetime, timezone
from urllib.parse import urlsplit

MAX_BODY = 8 * 1024 * 1024
SESSION = re.compile(r"[a-fA-F0-9]{8}")
VERSION = re.compile(r"[0-9]{1,6}(?:\.[0-9]{1,6}){0,3}")
EVENT = re.compile(r"[A-Za-z_][A-Za-z0-9_-]*(?:\.[A-Za-z0-9_-]+)*")
STATES = ("ok", "call", "error", "cancel", "missing")


class LogError(Exception):
    """Only these local messages may be displayed to the operator."""


def fetch():
    origin = os.environ.get("LARPTOK_API_ORIGIN", "")
    secret = os.environ.get("LARPTOK_ADMIN_SECRET", "")
    if not re.fullmatch(r"[\x21-\x7e]{1,4096}", secret):
        raise LogError("Check LARPTOK_ADMIN_SECRET")
    try:
        if not re.fullmatch(r"https://[A-Za-z0-9.\[\]:-]+/?", origin):
            raise ValueError
        url = urlsplit(origin)
        port = url.port
        if not url.hostname or port == 0 or url.netloc.endswith(":"):
            raise ValueError
    except ValueError:
        raise LogError("Check LARPTOK_API_ORIGIN (HTTPS origin only)") from None

    # A single direct request: never forward the admin header to a redirect.
    connection = http.client.HTTPSConnection(url.hostname, port, timeout=15)
    try:
        connection.request("GET", "/admin/debug/logs", headers={"X-Admin-Secret": secret})
        response = connection.getresponse()
        if response.status != 200:
            raise LogError(f"Device logs API returned HTTP {response.status}")
        body = response.read(MAX_BODY + 1)
    finally:
        connection.close()
    if len(body) > MAX_BODY:
        raise LogError("Device log response too large")
    try:
        data = json.loads(body.decode("utf-8"))
    except (ValueError, RecursionError):
        raise LogError("Invalid device log response") from None
    if not isinstance(data, dict) or data.get("ok") is not True or not isinstance(data.get("logs"), list):
        raise LogError("Invalid device log response")
    return data["logs"]


def parse_report(line):
    if not isinstance(line, str) or len(line) > 131072:
        return None
    try:
        data = json.loads(line)
    except (ValueError, RecursionError):
        return None
    if not isinstance(data, dict) or data.get("app") != "LarpTok":
        return None
    if type(data.get("schema")) is not int or data["schema"] != 1:
        return None
    fields = ("session", "ios", "tiktok", "version")
    for key in fields:
        value = data.get(key)
        pattern = SESSION if key == "session" else VERSION
        if not isinstance(value, str) or not pattern.fullmatch(value):
            return None
    events = data.get("events")
    if not isinstance(events, list) or len(events) > 1024:
        return None
    clean = []
    for row in events:
        if not isinstance(row, list) or len(row) != 3:
            continue
        name, state, count = row
        if (isinstance(name, str) and len(name) <= 128 and EVENT.fullmatch(name)
                and state in STATES and type(count) is int and 0 <= count <= 2147483647):
            clean.append((name, state, count))
    if events and not clean:
        return None
    sent = data.get("sentAt")
    if sent is not None and (type(sent) is not int or not 0 <= sent <= 4102444800):
        return None
    return {key: data[key] for key in fields} | {"events": clean, "sentAt": sent}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--list", action="store_true", help="List sessions, newest first")
    mode.add_argument("--session", metavar="ID", help="Show the latest report for an 8-digit hex session")
    args = parser.parse_args(argv)
    if args.session is not None and not SESSION.fullmatch(args.session):
        parser.error("Expected an 8-digit hexadecimal session ID")
    try:
        lines = fetch()
    except LogError as exc:
        print(exc, file=sys.stderr)
        return 1
    except (ValueError, OSError, http.client.HTTPException):
        print("Device logs API connection failed", file=sys.stderr)
        return 1
    seen = set()
    for line in lines:
        report = parse_report(line)
        if not report:
            continue
        session = report["session"].lower()
        if session in seen or (args.session and session != args.session.lower()):
            continue
        seen.add(session)
        stamp = report["sentAt"]
        when = datetime.fromtimestamp(stamp, timezone.utc).strftime("  %Y-%m-%d %H:%M:%S UTC") if stamp is not None else ""
        print(f"{session}{when}  iOS {report['ios']}  TikTok {report['tiktok']}  LarpTok {report['version']}")
        if not args.list:
            for name, state, count in report["events"]:
                print(f"{name}  {state}  {count}")
            break
    if not seen:
        print("No matching LarpTok reports", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
