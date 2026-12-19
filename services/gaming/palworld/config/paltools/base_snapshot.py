# SPDX-License-Identifier: AGPL-3.0-only
"""One-shot, trial-only import of anonymous BaseCampPal counts. Run as steam."""
import base64
from collections import Counter
from contextlib import closing
from http.client import HTTPConnection, HTTPException
import json
import os
from pathlib import Path
import re
import tempfile
import time

MAX_BYTES = 8 * 1024 * 1024
CACHE = Path("palladium-private/.state/base-counts.txt")


def snapshot():
    password = os.environ["ADMIN_PASSWORD"]
    if not password or os.getenv("ENABLE_GAMEDATA_API", "").lower() != "true":
        raise ValueError
    auth = base64.b64encode(("admin:" + password).encode()).decode("ascii")
    port = int(os.getenv("REST_API_PORT", "8212"))
    with closing(HTTPConnection("127.0.0.1", port, timeout=8)) as conn:
        conn.request("GET", "/v1/api/game-data", headers={"Authorization": "Basic " + auth})
        response = conn.getresponse()
        if response.status != 200:
            raise ValueError
        data = response.read(MAX_BYTES + 1)
        if len(data) > MAX_BYTES:
            raise ValueError
    return json.loads(data)["ActorData"]


def label(value):
    if isinstance(value, str) and re.fullmatch(r"[A-Za-z0-9_]{1,56}", value):
        return value
    return "unknown"


def aggregate(actors):
    if not isinstance(actors, list):
        raise ValueError
    boxes = workers = active = observed = injured = checked = 0
    groups = Counter()
    for actor in actors:
        if actor["Type"] == "PalBox":
            boxes += 1
            continue
        if actor["Type"] != "Character":
            raise ValueError
        if actor["UnitType"] != "BaseCampPal":
            continue
        workers += 1
        state = actor.get("IsActive")
        if state in ("true", "false", True, False):
            observed += 1
            active += state in ("true", True)
        hp, maximum = actor.get("HP"), actor.get("MaxHP")
        if type(hp) is int and type(maximum) is int and maximum > 0:
            checked += 1
            injured += hp < maximum
        groups[label(actor.get("Class")), label(actor.get("AI_Action") or actor.get("Action"))] += 1
        if len(groups) > 200:
            raise ValueError
    yield f"Boxes {boxes} workers {workers} active {active}/{observed} belowMaxHP {injured}/{checked}"
    for (kind, action), count in sorted(groups.items()):
        yield f"{count}x {kind} action {action}"


def refresh():
    if os.getenv("PALTOOLS_TRIAL") != "true":
        raise ValueError
    CACHE.unlink(missing_ok=True)
    started = int(time.time())
    lines = list(aggregate(snapshot()))
    with tempfile.NamedTemporaryFile("w", dir=CACHE.parent, delete=False) as stream:
        print(started, *lines, sep="\n", file=stream)
    os.replace(stream.name, CACHE)


if __name__ == "__main__":
    try:
        refresh()
    except (OSError, HTTPException, KeyError, ValueError, TypeError, RecursionError):
        raise SystemExit("No base snapshot. Check trial flag, private REST, schema and limits.") from None
