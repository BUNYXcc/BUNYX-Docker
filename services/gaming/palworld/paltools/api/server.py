# SPDX-License-Identifier: AGPL-3.0-only
"""Private trial gateway. One owner, one local durable ledger, one request slot."""
import json
import ipaddress
import os
import re
import secrets
import sqlite3
import struct
import sys
import tempfile
import time
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

STATIC = {
    "/": "text/html", "/index.html": "text/html",
    "/style.css": "text/css", "/reference.css": "text/css",
    "/app.js": "text/javascript", "/metadata.js": "text/javascript",
    "/reference.js": "text/javascript",
}
IDENTIFIER = re.compile("[A-Za-z0-9_]{1,128}")
HEX = re.compile("[0-9a-fA-F]{32}")
ART = re.compile("/art/(items|pals)/([A-Za-z0-9_]{1,128})[.]webp")


def player(value):
    return isinstance(value, str) and HEX.fullmatch(value) and int(value, 16) != 0


def positive(n, high):
    return re.fullmatch("[1-9][0-9]{0,9}", n) and int(n) <= high


def valid(command, args, catalog):
    if not isinstance(args, list) or not all(isinstance(a, str) and IDENTIFIER.fullmatch(a) for a in args):
        return False
    if command == "count":
        return len(args) == 1 and args[0] in catalog["items"]
    if command == "give":
        return len(args) == 2 and args[0] in catalog["items"] and positive(args[1], 9999)
    if command in ("pal.spawn", "pal.give"):
        if len(args) != 2 or args[0] not in catalog["pals"] or not positive(args[1], 100):
            return False
        special = r"^(boss_|gym_|raid_|predator_|summon_|police_|quest_|yakushimaboss)|_quest_|_oilrig$|_tower$"
        return command != "pal.give" or not re.search(special, args[0], re.IGNORECASE)
    if command in ("xp", "tech.points", "tech.ancient"):
        if len(args) != 1 or not positive(args[0], 2147483647 if command == "xp" else 9999):
            return False
        n = int(args[0])
        return command != "xp" or struct.unpack("f", struct.pack("f", n))[0] == n
    if command in ("heal", "tp", "base.status"):
        return not args
    if command == "god":
        return args in (["on"], ["off"])
    if command in ("base.workers", "pal.list"):
        return not args or (len(args) == 1 and positive(args[0], 999))
    if command == "pal.inspect":
        return (len(args) in (1, 2) and re.fullmatch("[0-9a-fA-F]{12}|[0-9a-fA-F]{32}", args[0])
                and int(args[0], 16) and (len(args) == 1 or positive(args[1], 4)))
    return False


def strict_object(pairs):
    obj = dict(pairs)
    if len(obj) != len(pairs):
        raise ValueError
    return obj


def snapshot(path):
    try:
        with path.open("rb") as stream:
            raw = stream.read(65537)
        if len(raw) <= 65536:
            value = json.loads(raw, object_pairs_hook=strict_object)
            if isinstance(value, dict):
                return value
    except (OSError, ValueError, RecursionError):
        pass
    return {}


class App:
    def __init__(self, web, bridge, state, host, uid, owner, key, proxy_key, peers, mode, approval):
        self.peers = {str(ipaddress.IPv4Address(ip)) for ip in peers.split(",")}
        net = ipaddress.IPv4Network("100.64.0.0/10")
        if not (re.fullmatch(r"[a-z0-9-]+(?:[.][a-z0-9-]+)+", host)
                and ((mode == "trusted" and not uid)
                     or (mode == "authentik" and re.fullmatch("[a-zA-Z0-9._-]{1,128}", uid)))
                and re.fullmatch("[0-9a-f]{64}", proxy_key) and proxy_key != key
                and all(ipaddress.IPv4Address(ip) in net for ip in self.peers)
                and player(owner) and re.fullmatch("[0-9a-f]{64}", key)):
            raise ValueError("Invalid private proxy, owner or trial identity")
        self.host, self.uid, self.owner, self.key = host, uid, owner.upper(), key
        self.proxy_key, self.approval = proxy_key, approval
        self.challenge = secrets.token_hex(12)
        self.csrf = secrets.token_hex(32)
        self.web, self.bridge = web, bridge
        data = (web / "metadata.js").read_text(encoding="utf-8")
        metadata = json.loads(data.partition("window.PT_DATA=")[2].strip().removesuffix(";"))
        if str(metadata["build"]) != "27199143":
            raise ValueError("Review game metadata pin")
        self.catalog = {kind: {row["id"] for row in metadata[kind]} for kind in ("items", "pals")}
        self.db = sqlite3.connect(state / "audit.sqlite")
        self.db.row_factory = sqlite3.Row
        self.db.execute("PRAGMA synchronous=FULL")
        self.db.execute("""CREATE TABLE IF NOT EXISTS actions(
            id TEXT PRIMARY KEY, timestamp INTEGER, owner TEXT, command TEXT,
            target TEXT, args TEXT, status TEXT)""")

    def live(self):
        data = snapshot(self.bridge / "status.json")
        stamp = data.get("timestamp")
        roster, enabled = data.get("players"), data.get("enabled")
        offline = dict(online=False, players=[], enabled=[], ownerId=self.owner)
        if not (data.get("online") is True and type(stamp) is int and 0 <= int(time.time()) - stamp <= 30
                and data.get("ownerId") == self.owner and data.get("version") == "1.1.0.106683"
                and data.get("build") == "27199143" and data.get("palladium") == "4.27.6"
                and data.get("ue4ss") == "GH1" and data.get("paltools") == "0.1.0"
                and isinstance(roster, list) and isinstance(enabled, list)
                and all(isinstance(key, str) for key in enabled)):
            return offline
        players = {}
        for row in roster:
            if not (isinstance(row, dict) and player(row.get("id")) and isinstance(row.get("name"), str)):
                return offline
            uid = row["id"].upper()
            if uid in players:
                return offline
            players[uid] = {"id": uid, "name": row["name"][:128]}
        keys = ("online", "timestamp", "ownerId", "build", "version", "uptime", "cpu", "memory",
                "ue4ss", "palladium", "paltools", "enabled")
        return {key: data.get(key) for key in keys} | {"players": list(players.values())}

    def status(self):
        result = snapshot(self.bridge / "result.json")
        last = None
        if (isinstance(result.get("id"), str) and HEX.fullmatch(result["id"])
                and result.get("status") in ("reply", "refused") and isinstance(result.get("message"), str)):
            with self.db:
                cursor = self.db.execute("UPDATE actions SET status=? WHERE id=? AND owner=? AND status!=?",
                                         (result["status"], result["id"], self.owner, result["status"]))
                known = cursor.rowcount or self.db.execute("SELECT 1 FROM actions WHERE id=? AND owner=?",
                                                           (result["id"], self.owner)).fetchone()
            if known:
                last = {key: result[key] for key in ("id", "status", "message")}
        history = self.db.execute("""SELECT id,timestamp,command,target,args,status FROM actions
                                     WHERE owner=? ORDER BY rowid DESC LIMIT 30""", (self.owner,))
        actions = [dict(row) | {"args": json.loads(row["args"])} for row in history]
        return self.live() | dict(csrf=self.csrf, actions=actions, result=last)

    def enqueue(self, body):
        if not isinstance(body, dict) or set(body) != {"id", "command", "target", "args"}:
            return 400, {"error": "Expected id, command, target and args."}
        rid, command, target, args = (body[k] for k in ("id", "command", "target", "args"))
        if not (player(rid) and player(target) and isinstance(command, str) and valid(command, args, self.catalog)):
            return 400, {"error": "Invalid command, target, identifier or argument."}
        rid, target = rid.lower(), target.upper()
        previous = self.db.execute("SELECT status FROM actions WHERE id=?", (rid,)).fetchone()
        if previous:
            return 409, {"id": rid, "status": previous[0], "error": "Request already recorded. Verify the effect."}
        data = self.live()
        if not data["online"]:
            return 503, {"error": "Trial offline, mismatched or stale."}
        if command not in data["enabled"]:
            return 403, {"error": "Command disabled on this trial."}
        if target not in {p["id"] for p in data["players"]} or (command == "tp" and target == self.owner):
            return 400, {"error": "Select a valid connected recipient."}

        slot = self.bridge / "next.req"
        if slot.exists():
            return 503, {"error": "Another request is pending."}
        now = int(time.time())
        # Commit first. A crash on either side of publication leaves this ID
        # spent. An uncertain operation must never be replayed automatically.
        with self.db:
            self.db.execute("INSERT INTO actions VALUES(?,?,?,?,?,?,?)",
                            (rid, now, self.owner, command, target, json.dumps(args), "uncertain"))
        with tempfile.NamedTemporaryFile(dir=self.bridge, mode="w", encoding="ascii") as file:
            file.write("\t".join([self.key, rid, str(now), self.owner, target, command, *args]))
            file.flush()
            os.fsync(file.fileno())
            os.link(file.name, slot)
        with self.db:
            self.db.execute("UPDATE actions SET status='queued' WHERE id=?", (rid,))
        return 202, {"id": rid, "status": "queued"}


class Handler(BaseHTTPRequestHandler):
    server_version = "PalTools"
    sys_version = ""
    timeout = 8

    def log_message(self, *args):
        # Never log headers, request targets or unvalidated input.
        pass

    def respond(self, code, data, content="application/json"):
        raw = data if isinstance(data, bytes) else json.dumps(data, allow_nan=False).encode()
        self.send_response(code)
        self.send_header("Content-Type", content)
        self.send_header("Content-Length", str(len(raw)))
        self.send_header("Cache-Control", "private, no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("Content-Security-Policy", "default-src 'none'; script-src 'self'; style-src 'self'; "
                         "img-src 'self'; font-src 'self'; connect-src 'self'; base-uri 'none'; "
                         "form-action 'none'; frame-ancestors 'none'")
        self.end_headers()
        self.wfile.write(raw)

    def exact(self, header, value):
        supplied = self.headers.get_all(header, [])
        return len(supplied) == 1 and supplied[0].isascii() and secrets.compare_digest(supplied[0], value)

    def route(self):
        app = self.server.app
        # Traefik's IPAllowList checks its TCP peer before forwarding.
        # Reject direct connections, untrusted chains and duplicate headers.
        peer = self.headers.get("X-Forwarded-For")
        if not (self.client_address[0] == "127.0.0.1" and self.exact("Host", app.host)
                and self.exact("X-PalTools-Proxy", app.proxy_key)
                and self.exact("X-Forwarded-Proto", "https") and peer in app.peers
                and self.exact("X-Forwarded-For", peer)
                and (not app.uid or self.exact("X-Authentik-Uid", app.uid))):
            return 403, {"error": "Owner authentication required."}
        if not app.approval.is_file() or app.approval.read_text() != app.challenge:
            if self.command == "GET" and self.path in ("/", "/api/status"):
                return 200, {"boundaryTest": True, "code": app.challenge}
            return 403, {"error": "Boundary testing only."}
        if self.command == "GET":
            if self.path == "/api/status":
                return 200, app.status()
            art = ART.fullmatch(self.path)
            if self.path in STATIC or (art and art[2] in app.catalog[art[1]]):
                name = "index.html" if self.path == "/" else self.path[1:]
                file = app.web / name
                if file.resolve() == file and file.is_file() and file.stat().st_size <= 8 * 1024 * 1024:
                    return 200, file.read_bytes(), "image/webp" if art else STATIC[self.path]
        elif self.path == "/api/actions":
            if not (self.exact("Origin", "https://" + app.host) and self.exact("X-PalTools-CSRF", app.csrf)):
                return 403, {"error": "Refresh the authenticated owner page."}
            if (not self.exact("Content-Type", "application/json") or "Transfer-Encoding" in self.headers
                    or "Content-Encoding" in self.headers):
                return 415, {"error": "Use plain JSON."}
            lengths = self.headers.get_all("Content-Length", [])
            if len(lengths) != 1 or not positive(lengths[0], 2048):
                return 413, {"error": "Invalid body length."}
            raw = self.rfile.read(int(lengths[0]))
            if len(raw) != int(lengths[0]):
                return 400, {"error": "Incomplete body."}
            try:
                body = json.loads(raw.decode(), object_pairs_hook=strict_object)
            except (ValueError, RecursionError):
                return 400, {"error": "Invalid JSON."}
            return app.enqueue(body)
        return 404, {"error": "Unknown route."}

    def do_GET(self):
        try:
            response = self.route()
            if response[0] >= 400:
                print("request refused", self.command, response[0], file=sys.stderr)
            self.respond(*response)
        except (sqlite3.Error, OSError, ValueError):
            self.respond(503, {"error": "Status uncertain. Inspect trial before any retry."})

    do_POST = do_GET


if __name__ == "__main__":
    os.umask(0o077)
    config = App(Path("/web"), Path("/bridge"), Path("/state"), os.environ["PALTOOLS_HOST"],
                 os.getenv("PALTOOLS_AUTHENTIK_UID", ""), os.environ["PALWORLD_PALLADIUM_ADMINS"],
                 Path("/run/secrets/paltools").read_text().removesuffix("\n"),
                 Path("/run/secrets/proxy").read_text().removesuffix("\n"), os.environ["PALTOOLS_OWNER_PEERS"],
                 os.environ["PALTOOLS_AUTH_MODE"], Path("/tmp/boundary-approved"))
    # Host networking shares Debian loopback with private Traefik. Never bind a wildcard.
    with HTTPServer(("127.0.0.1", 18765), Handler) as server:
        server.app = config
        server.serve_forever()
