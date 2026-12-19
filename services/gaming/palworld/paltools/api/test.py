"""Exercise real request parsing on in-memory streams. No network or game required."""
import contextlib
import io
import json
from pathlib import Path
import tempfile
import time
from types import SimpleNamespace
import unittest

from server import App, Handler, valid

OWNER, OTHER, RID = "A" * 32, "B" * 32, "c" * 32
HOST, UID, KEY = "tools.example.com", "owner", "a" * 64
PROXY, PEER = "127.0.0.1", "100.77.8.7"
ORDER = {"id": RID, "command": "give", "target": OTHER, "args": ["Wood", "1000"]}


class Wire:
    def __init__(self, raw):
        self.request = io.BytesIO(raw)
        self.reply = bytearray()

    def makefile(self, *args):
        return self.request

    def sendall(self, chunk):
        self.reply.extend(chunk)

    def settimeout(self, seconds):
        pass


class Api(unittest.TestCase):
    def start(self, mode="trusted", uid="", peers=PEER):
        self.app = App(Path(__file__).resolve().parent.parent / "web", self.root, self.root,
                       HOST, uid, OWNER, KEY, "b"*64, peers, mode, self.root / "approved")
        self.addCleanup(self.app.db.close)
        self.app.approval.write_text(self.app.challenge)

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.start()
        self.heartbeat()

    def heartbeat(self, **changes):
        sample = {"timestamp": int(time.time()), "online": True, "ownerId": OWNER,
                  "version": "1.1.0.106683", "build": "27199143", "palladium": "4.27.6",
                  "ue4ss": "GH1", "paltools": "0.1.0", "enabled": ["give", "xp", "pal.inspect"],
                  "players": [{"id": OTHER, "name": "Trial"}, {"id": OWNER, "name": "Owner"}]}
        (self.root / "status.json").write_text(json.dumps(sample | changes))

    def send(self, path="/api/actions", body=ORDER, code=403, headers=None, more="", remote=PROXY):
        payload = b"" if body is None else (body if isinstance(body, bytes) else json.dumps(body).encode())
        method = "GET" if body is None else "POST"
        fields = {"X-PalTools-Proxy": self.app.proxy_key, "Host": HOST, "X-Forwarded-Proto": "https", "X-Forwarded-For": PEER,
                  "Origin": "https://" + HOST, "X-PalTools-CSRF": self.app.csrf,
                  "Content-Type": "application/json", "Content-Length": len(payload)} | (headers or {})
        raw = f"{method} {path} HTTP/1.1\r\n"
        raw += "".join(f"{k}: {v}\r\n" for k, v in fields.items()) + more + "\r\n"
        wire = Wire(raw.encode() + payload)
        log = io.StringIO()
        with contextlib.redirect_stderr(log):
            Handler(wire, (remote, 1), SimpleNamespace(app=self.app))
        header, _, response = wire.reply.partition(b"\r\n\r\n")
        self.assertEqual(int(header.split()[1]), code, bytes(response[:120]))
        for secret in [KEY, self.app.csrf, self.app.proxy_key]:
            self.assertNotIn(secret, log.getvalue())
        self.assertIn(b"frame-ancestors 'none'", header)
        return json.loads(response) if b"application/json" in header else response

    def test_boundary(self):
        self.app.approval.write_text("old-startup-code")
        self.send()
        self.app.approval.unlink()
        for path in ("/", "/api/status"):
            self.assertEqual(self.send(path, None, 200), {"boundaryTest": True, "code": self.app.challenge})
            self.send(path, None, headers={"X-PalTools-Proxy": ""})
        self.send("/app.js", None)
        self.send()
        self.assertFalse((self.root / "next.req").exists())
        self.app.approval.write_text(self.app.challenge)
        self.send(headers={"X-PalTools-Proxy": KEY})
        self.send(more="X-PalTools-Proxy: " + self.app.proxy_key + "\r\n")

    def test_auth(self):
        for mode, uid, peers in [("", "", PEER), ("authentik", "", PEER), ("trusted", UID, PEER),
                                 ("trusted", "", ""), ("trusted", "", "100.64.0.0/10"), ("trusted", "", "192.168.1.5")]:
            with self.assertRaises(ValueError):
                self.start(mode, uid, peers)
        for ip in ("100.77.8.8", "192.168.1.100", "203.0.113.10", "172.22.0.2"):
            for path in ("/", "/api/status"):
                self.send(path, None, remote=ip)
                self.send(path, None, headers={"X-Forwarded-For": ip, "X-Authentik-Uid": UID})
            self.send(remote=ip)
            self.send(headers={"X-Forwarded-For": ip})
        for bad in [{"Host": "wrong"}, {"X-Forwarded-Proto": "http"}, {"X-Forwarded-For": PEER + ", " + PEER}]:
            self.send("/", None, headers=bad)
            self.send("/api/status", None, headers=bad)
            self.send(headers=bad)
        self.send(more="X-Forwarded-For: 100.77.8.7\r\n")
        self.send(headers={"Origin": "null"})
        self.send(headers={"X-PalTools-CSRF": "wrong"})
        self.send(headers={"Content-Type": "text/plain"}, code=415)
        self.send(headers={"Content-Length": 4096}, code=413)
        self.assertFalse((self.root / "next.req").exists())
        self.assertIn(b"PalTools", self.send("/", None, 200))
        self.send("/../api/server.py", None, 404)
        self.send("/art/items/../Wood.webp", None, 404)

    def test_optional_authentik(self):
        self.app.db.close()
        self.start("authentik", UID)
        self.send("/", None)
        self.send("/api/status", None, headers={"X-Authentik-Uid": "guest"})
        self.send(headers={"X-Authentik-Uid": UID}, more="X-Authentik-Uid: owner\r\n")
        self.send("/api/status", None, 200, {"X-Authentik-Uid": UID})
        self.send(headers={"X-Authentik-Uid": UID}, code=202)

    def test_offline(self):
        for changes in [{"timestamp": int(time.time()) - 31}, {"build": "new"}, {"ownerId": OTHER}]:
            self.heartbeat(**changes)
            self.assertFalse(self.send("/api/status", None, 200)["online"])
            self.send(code=503)
        self.heartbeat(enabled=[])
        self.send()
        self.assertFalse((self.root / "next.req").exists())

    def test_duplicate(self):
        self.send(code=202)
        slot = self.root / "next.req"
        key, rid, stamp, owner, target, command, item, n = slot.read_text().split("\t")
        self.assertTrue(stamp.isdigit() and key == KEY)
        self.assertEqual([rid, owner, target, command, item, n], [RID, OWNER, OTHER, "give", "Wood", "1000"])
        another = ORDER | {"id": "d" * 32}
        self.send(body=another, code=503)
        slot.unlink()
        (self.root / "result.json").write_text(json.dumps({"id": RID, "status": "reply", "message": "Check"}))
        self.app.db.close()
        self.start()
        reply = self.send("/api/status", None, 200)
        self.assertEqual(reply["result"]["id"], RID)
        self.assertEqual(reply["actions"][0]["status"], "reply")
        self.send(body=ORDER | {"id": RID.upper()}, code=409)
        self.assertFalse(slot.exists())
        self.send(body=another, code=202)

    def test_command_shapes(self):
        allowed = {
            "count": ["Wood"], "give": ["Wood", "9999"], "xp": ["2147483520"],
            "pal.spawn": ["SheepBall", "100"], "pal.give": ["SheepBall", "1"],
            "pal.inspect": [RID, "4"], "pal.list": ["2"], "heal": [], "tp": [],
            "god": ["off"], "tech.points": ["1"], "tech.ancient": ["9999"],
            "base.status": [], "base.workers": ["1"],
        }
        for command, args in allowed.items():
            self.assertTrue(valid(command, args, self.app.catalog), command)
            self.assertFalse(valid(command, [*args, "!"], self.app.catalog), command)
        for command, args in [("xp", ["2147483648"]), ("xp", ["2147483647"]),
                              ("pal.give", ["BOSS_SheepBall", "5"]), ("god", ["yes"]), ("pal.edit", [RID, "level", "3"]),
                              ("pal.spawn", ["SheepBall", "101"]), ("pal.give", ["Unknown", "1"])]:
            self.assertFalse(valid(command, args, self.app.catalog), command)

    def test_validation(self):
        self.send(body=b'{"id":1,"id":2}', code=400)
        for bad in [{"command": "raw"}, {"target": RID}, {"target": "0" * 32}, {"id": "invalid"},
                    {"args": ["Wood", "-1"]}, {"args": ["Wood", "10000"]}, {"args": ["Wood\t", "1"]},
                    {"args": ["NotARealItem", "1"]}, {"args": ["Wood", 1]}, {"args": ["Wood", "1\nxp"]},
                    {"command": "pal.inspect", "args": [RID, "5"]}, {"lua": "error()"}]:
            self.send(body=ORDER | bad, code=400)
        self.assertFalse((self.root / "next.req").exists())


if __name__ == "__main__":
    unittest.main()
