"""Offline checks for the checked-in dashboard and chat references."""
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent
js = (ROOT.parent / "web/metadata.js").read_text(encoding="utf-8")
assert js.startswith("window.PT_DATA=") and js.endswith(";\n")
assert "://" not in js and "<" not in js
data = json.loads(js[len("window.PT_DATA="):-2])
assert data["build"] == "27199143" and data["itemBuild"] == "24575825"
tables = {}
for kind, count in dict(items=2466, pals=753, active=384, passives=88, technologies=588).items():
    records = data[kind]
    tables[kind] = {r["id"]: r for r in records}
    assert len(tables[kind]) == count == len(records)
    assert all(re.fullmatch("[A-Za-z0-9_]+", r["id"]) and r["name"] for r in records)
assert all(set(p["skills"]) <= tables["active"].keys() for p in data["pals"])
assert all(i["stack"] > 0 and i["category"] and i["description"] for i in data["items"])
assert tables["items"]["Wood"]["stack"] == 9999
assert tables["items"]["PalSphere"]["category"] == "Pal Spheres"
lamball = tables["pals"]["SheepBall"]
assert lamball["number"] == "001" and lamball["work"]["Farming"] == 1
assert lamball["partner"] == "Fluffy Shield" and "Unique_SheepBall_Roll" in lamball["skills"]
assert tables["technologies"]["AIcore"]["level"] == 67
assert tables["passives"]["CraftSpeed_up2"]["name"] == "Artisan"
for filename, kinds in [("active", ["active"]), ("catalog", ["items", "pals", "passives"])]:
    lua = (ROOT.parents[1] / "config/paltools" / (filename + ".lua")).read_text(encoding="utf-8")
    pairs = re.findall(r'^ +\["(\w+)"\] = (".*"),$', lua, re.MULTILINE)
    assert [(key, json.loads(value)) for key, value in pairs] == [
        (r["id"], r["name"]) for kind in kinds for r in data[kind]
    ]
print("Dashboard and chat metadata checks passed")
