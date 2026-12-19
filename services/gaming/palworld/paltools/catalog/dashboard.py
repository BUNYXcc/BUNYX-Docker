"""Build the private dashboard's offline factual reference from three pinned trees."""
import json
from pathlib import Path
import sys

from generate import ROOT, SOURCES, checked

OUTPUT = ROOT.parent / "web" / "metadata.js"
EDITOR = {
    "item_data": "717a7b1789d7cdbbebe7db4109c2a574b9798e468db57da29869dcdbe7dc4030",
    "pal_data": "8a499d11fbfce7af9603379c8707b94513335ab04741fc670ecace0a14e40ab6",
    "pal_attacks": "f402b32d6609243fa1ecdb752119124cb64214e83371a0c24ef53b49705a7daa",
    "tech_data": "27428f3f0d23eda01fde01eb51aa7c42d510965900b78f66c1f648488f2a206e",
}
WORK = {
    "EmitFlame": "Kindling", "Watering": "Watering", "Seeding": "Planting",
    "GenerateElectricity": "Generating electricity", "Handcraft": "Handiwork",
    "Collection": "Gathering", "Deforest": "Lumbering", "Mining": "Mining",
    "OilExtraction": "Oil extraction", "ProductMedicine": "Medicine production",
    "Cool": "Cooling", "Transport": "Transporting", "MonsterFarm": "Farming",
}
CATEGORIES = {
    "Material": "Materials", "Accessory": "Accessories", "Ammo": "Ammunition",
    "Essential": "Key items", "Glider": "Gliders", "CaptureItemModifier": "Sphere modules",
    "Consume": "Consumables", "Blueprint": "Blueprints", "Food": "Food", "Armor": "Armor",
    "Weapon": "Weapons", "MonsterEquipWeapon": "Weapons", "SpecialWeapon": "Weapons",
}
# Curated from English structure/facility descriptions. Not an engine type.
BUILDING = {"Wood", "Stone", "Cement", "MachineParts", "Pal_crystal_S", "StainlessSteel"}


DESCRIPTIONS = {
    "SPWeaponCaptureBall": "Capture sphere for wild Pals.",
    "CaptureItemModifier": "Sphere module for capture equipment.",
    "Blueprint": "Schematic for crafting equipment.",
    "Essential_PalGear": "Pal gear for a species-specific ability.",
    "ConsumeWazaMachine": "Skill fruit for teaching an active skill.",
    "ConsumeTechnologyBook": "Consumable for technology points.",
    "ConsumeAncientTechnologyBook": "Consumable for ancient technology points.",
    "ConsumeBullet": "Ammunition for compatible weapons.",
    "ConsumePalWorkSuitabilityUp": "Consumable for improving work suitability.",
    "MaterialPalEgg": "Egg for a Pal incubator.",
    "MaterialOre": "Ore used in crafting or refining.",
    "MaterialIngot": "Refined material used in crafting.",
    "MaterialMonster": "Pal material for crafting.",
    "MaterialProccessing": "Processed crafting material.",
    "FoodDishMeat": "Prepared meat dish.",
    "FoodDishFish": "Prepared fish dish.",
    "FoodDishVegetable": "Prepared vegetable dish.",
    "ArmorHead": "Protective equipment for the head.",
    "ArmorBody": "Protective equipment for the body.",
    "Shield": "Shield equipment.",
    "Money": "Currency for trading.",
}


def item(row, source):
    category = CATEGORIES[source["TypeA"]]
    subtype = source["TypeB"]
    if row["id"] in BUILDING:
        category = "Building materials"
    elif subtype in ("Medicine", "Drug", "ConsumeBandage"):
        category = "Medicine"
    elif subtype == "SPWeaponCaptureBall":
        category = "Pal Spheres"
    stats = dict(source["Stats"], Durability=source["MaxDurability"], Magazine=source["MagazineSize"])
    props = {k: v for k, v in stats.items() if v}
    # Generate factual summaries. No game description text or icon files.
    summary = DESCRIPTIONS.get(subtype, f"{source['Group']} group · {subtype}")
    if row["id"] in BUILDING:
        summary = "Material used in structures or facilities."
    if source["Disabled"] or source["MonsterOnly"]:
        summary += " · flagged disabled or monster-only"
    return dict(row, category=category, rarity=source["Rarity"], description=summary,
                stack=source["MaxStackCount"], properties=props)


def short(key):
    return key.split("::")[-1]


def pal(row, source, partners):
    number = source["PaldeckIndex"]
    work = {WORK[short(k)]: v for k, v in source["Suitabilities"].items() if v > 0}
    skills = sorted(source["Attacks"], key=source["Attacks"].get)
    result = dict(id=row["id"], name=row["name"], variant=row["variant"],
                  elements=source["Elements"], rarity=source["Parameters"]["Rarity"],
                  stats=source["Stats"], work=work, skills=[short(k) for k in skills])
    if number > 0:
        result["number"] = f'{number:03d}{source["PaldeckSuffix"]}'
        key = (row["name"], tuple(sorted(source["Elements"])))
        if source["VariantKind"] == "base" and key in partners:
            result["partner"] = partners[key]
    return result


def named(key, record):
    label = record["I18n"]["en"]["Name"]
    return {"id": key, "name": key if label in ("", "-", "en Text") or label.startswith("EPalWazaID::") else label}


def active(key, source):
    element = source["Element"]
    elements = {"Normal": "Neutral", "Leaf": "Grass", "Earth": "Ground", "Electricity": "Electric"}
    return dict(named(short(key), source), element=elements.get(element, element),
                cooldown=source["CT"], power=source["Power"], category=source["Category"],
                disabled=source["Disabled"] or source["Invalid"])


def build(palladium, editor, dex):
    src = palladium / "packages/shared/game-data"
    data = {k: json.loads(checked(src / (name + ".json"), sha)) for k, (name, sha) in SOURCES.items()}
    tables = editor / "src/palworld_pal_editor/assets/data"
    extra = {k: json.loads(checked(tables / (k + ".json"), sha)) for k, sha in EDITOR.items()}
    auras = json.loads(checked(dex / "src/pals.json",
                                "cf53ee4de869fcdf36d7483f7062a1b5cb6d8aff186ff971015c14d79280c10a"))
    partners = {}
    for p in auras:
        key = (p["name"], tuple(sorted(t["name"].title() for t in p["types"])))
        if key in partners:
            raise SystemExit(f"Ambiguous partner data for {p['name']}")
        if p.get("aura", {}).get("name"):
            partners[key] = p["aura"]["name"].replace("_", " ").title()
    manifest = json.loads(checked(tables.parent / "tools/item_provenance.json",
                                  "b18c4cbd99e844b965e26487043340683aaea7151bf4386f451aeb99d68f4429"))
    if manifest["catalog_sha256"] != EDITOR["item_data"]:
        raise SystemExit("Mismatched item provenance")
    for kind in ("item", "pal"):
        if {r["id"] for r in data[kind]} != set(extra[kind + "_data"]):
            raise SystemExit("Mismatched " + kind + " catalog")
    return {
        "build": "27199143",
        "itemBuild": manifest["game_build"],
        "items": [item(r, extra["item_data"][r["id"]]) for r in data["item"]],
        "pals": [pal(r, extra["pal_data"][r["id"]], partners) for r in data["pal"]],
        "passives": data["passive"],
        "active": [active(k, v) for k, v in extra["pal_attacks"].items()],
        "technologies": [dict(named(k, v), cost=v["Cost"], level=v["Level"], ancient=v["BossTechnology"])
                         for k, v in extra["tech_data"].items()],
    }


def main(palladium, editor, dex):
    data = build(palladium, editor, dex)
    for directory, repo, title, sha in [
        ("editor", editor, "Palworld Pal Editor", "8b1ba204bb69a0ade2bfcf65ef294a920f6bb361b317dba43c7ef29d96332b9b"),
        ("paldex", dex, "Palworld Paldex API", "97cf091cda1c37d465eada8f913e16025c06d4ea0fc9516303357d20c5620e7b"),
    ]:
        license_text = checked(repo / "LICENSE", sha).rstrip()
        path = ROOT / "license" / directory
        path.mkdir(exist_ok=True)
        (path / "README.md").write_text(f"# {title} license\n\n```text\n{license_text}\n```\n", encoding="utf-8")
    rows = [
        "# Active skills", "",
        "All 384 [reference](README.md) records. Use `!search active roly poly`.",
        "A flag means the source marks a record invalid or disabled. No record guarantees assignability.", "",
        "| Name | EPalWazaID suffix | Element | Power | CT | Flagged |",
        "| --- | --- | --- | ---: | ---: | --- |",
    ]
    for a in sorted(data["active"], key=lambda entry: (entry["name"].lower(), entry["id"])):
        flag = "Yes" if a["disabled"] else ""
        rows.append(f'| {a["name"]} | `{a["id"]}` | {a["element"]} | {a["power"]} | {a["cooldown"]} | {flag} |')
    (ROOT / "active.md").write_text("\n".join(rows) + "\n", encoding="utf-8")
    lua = [
        "-- SPDX-License-Identifier: GPL-3.0-only",
        "-- Adapted from KrisCris/Palworld-Pal-Editor 1b40062. See paltools/catalog/README.md.",
        "-- Reference only, including disabled and special records. Do not use for grants.",
        "return {",
    ]
    for row in data["active"]:
        lua.append(f'    ["{row["id"]}"] = {json.dumps(row["name"], ensure_ascii=False)},')
    target = ROOT.parents[1] / "config/paltools/active.lua"
    target.write_text("\n".join(lua) + "\n}\n", encoding="utf-8")
    payload = json.dumps(data, allow_nan=False, separators=(",", ":")).replace("<", r"\u003c")
    OUTPUT.write_text("window.PT_DATA=" + payload + ";\n", encoding="utf-8")


if __name__ == "__main__":
    main(*map(Path, sys.argv[1:]))
