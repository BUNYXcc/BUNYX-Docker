# BUNYX PalTools identifier reference

| Reference | Entries | Chat lookup | Example internal ID |
| --- | ---: | --- | --- |
| [Items](item.md) | 2,466 | `!search item sphere` | `PalSphere` |
| [Pal species and variants](pal.md) | 753 | `!search pal lamball` | `SheepBall` |
| [Passive skills](passive.md) | 88 | `!search passive artisan` | `CraftSpeed_up2` |
| [Active skills](active.md) | 384 | `!search active roly poly` | `Unique_SheepBall_Roll` |

With search permission, enter 2–64 bytes of a name or ID. Spaces are allowed. Search ignores ASCII case and matches literal text. Exact IDs and names come first. Each reply shows the page number, total pages and up to three results. Append a page number to continue, for example `!search item sphere #2`. Copy IDs exactly, including case and underscores.

The first three references contain all entries in Palladium's pinned static tables. Active skills come from the separately pinned editor data below. Upstream extracted item and Pal records from game data and inferred Pal variants from IDs. Passive names come from implant items where available and otherwise from curated records. Tier is Palladium's classification. The reference preserves unresolved localization labels, which chat omits.

**A match does not establish that an ID is safe, grantable or supported in build 27199143.** Search reads local data without querying the running game. In particular, two entries labeled Lamball have variant `normal`. Use the confirmed `SheepBall` for ordinary Lamball. Avoid quest, boss and other special records. `Rare` identifies the Lucky passive alone and cannot establish Lucky status. Confirm new actions in an isolated trial world, including save and reload.

## Source and regeneration

BUNYX PalTools adapted the [Palladium 4.27.6 game data](https://github.com/argseby/Palladium/tree/2cdd24f8f0cfdd20f69f7cab873bb2f0e873d892/packages/shared/game-data) on 2026-12-18. The generated catalog.lua and first three reference tables retain the [GNU AGPL v3 license](license/README.md). The generator selects fields, formats the Lua maps and sorts the reference tables. The source JSON files and upstream license are pinned by SHA-256 in [generate.py](generate.py).

From `services/gaming/palworld/`, supply a local Palladium checkout at commit `2cdd24f8f0cfdd20f69f7cab873bb2f0e873d892`. Regeneration overwrites the generated files. The offline test needs only the checked-in files and Lua 5.4.

```sh
python3 paltools/catalog/generate.py /path/to/Palladium
lua5.4 paltools/catalog/test.lua
```

## Dashboard metadata and active skills

**Target game build 27199143. Item source build 24575825.** The item's source build comes from the editor's pinned `item_provenance.json`. The other upstream game builds are unconfirmed. These are offline reference snapshots. Their inclusion does not verify effects, stack limits, recipes, unlock prerequisites, level limits, availability or grant safety on the live server.

[dashboard.py](dashboard.py) builds [metadata.js](../web/metadata.js), [active.lua](../../config/paltools/active.lua) and [active.md](active.md) without contacting the network. The dashboard does not download art, call a third-party data API or need game files. Game commands work without JavaScript.

| Source | Scope and caveats | Terms |
| --- | --- | --- |
| [Palladium 4.27.6](https://github.com/argseby/Palladium/tree/2cdd24f8f0cfdd20f69f7cab873bb2f0e873d892/packages/shared/game-data) | IDs, names, variant labels and passive summaries | [AGPL v3](license/README.md) |
| [KrisCris Palworld Pal Editor](https://github.com/KrisCris/Palworld-Pal-Editor/tree/1b400624d25259b2b6b51b52b9eb359b231128d1/src/palworld_pal_editor/assets) | Numeric facts, classifications, Pal stats, skill and technology identifiers and names | [GPL v3](license/editor/README.md) |
| [Victor Eyer's Palworld Paldex API](https://github.com/mlg404/palworld-paldex-api/blob/9d613332b69599a1ad70625fc3f74b2efac353fb/src/pals.json) | Historical partner names for 132 base records matched by exact English name and elements. Numbering varies between snapshots. | [MIT](license/paldex/README.md) |

BUNYX PalTools selected, joined and reformatted these records on 2026-12-18. The GPL components retain GPL v3. The GPL and AGPL v3 combination provisions in section 13 apply. Preserve all three notices, the generators, exact source pins and access to corresponding source when distributing or serving the combined project. Game names and assets remain the property of their respective owners.

- **Items** — The editor and Palladium match on all 2,466 IDs. Categories group the editor's types. Building materials are a curated subset used for structures and facilities. Short summaries use type facts and original wording. Nonzero properties are source values. Rarity is a raw code, including 0 and outliers. Stack size refers to one stack and does not indicate how many units fit in a player's inventory.
- **Pals** — All 753 IDs match. Numbers use the editor's positive Paldeck index and suffix. Work entries are positive suitability values. Stats are species data before character modifiers. Learned attack IDs are sorted by source level. Special forms can have unusual or incomplete fields.
- **Active skills** — The ID is the portion after `EPalWazaID::`. Unresolved names fall back to the ID. The list retains 384 entries, including special moves and records flagged invalid or disabled. CT and power are reference values. No editing or assignment is implied.
- **Technology** — The 588 records expose the source level, cost and boss-technology flag. A matching ID does not prove that the game will accept a direct unlock.

From the service directory, provide local checkouts at the exact commits linked above. Only the referenced JSON and license files are read. Input changes fail checksum verification. Review diffs and trial-test again before targeting another build.

```sh
python3 -B paltools/catalog/dashboard.py /path/to/Palladium /path/to/Palworld-Pal-Editor /path/to/palworld-paldex-api
python3 -B paltools/catalog/test_metadata.py
lua5.4 paltools/catalog/test.lua
```

## Optional local artwork

Public upstream image URLs, asset paths and icon keys do not establish redistribution rights. This repository includes no game art or extraction utilities. Check the current game terms and your rights before using any local game export. Do not bypass asset protection or publish game archives. If permitted, export only individual icons locally and convert them to WebP. Otherwise keep the supplied placeholders or use your own licensed images.

On a private copy of the dashboard, place regular WebP files under `art/items/<ID>.webp` and `art/pals/<ID>.webp` beside `metadata.js`. For example, from the service directory in a private staging copy, before serving it, run the following with your own authorized files.

```sh
install -Dm644 /path/to/wood.webp paltools/web/art/items/Wood.webp
install -Dm644 /path/to/lamball.webp paltools/web/art/pals/SheepBall.webp
```

Use exact IDs and casing, even if the original icon key differs. Keep these files out of Git and public images. Enable local artwork in the dashboard. Check that unauthorized requests cannot retrieve icon paths and that missing files retain placeholders. Remove local icons when permission expires.
