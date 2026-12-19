# BUNYX PalTools · static reference v1

Extract the whole folder and open **index.html** in a modern browser with JavaScript enabled. Keep the styles, scripts, versioned data and notices together. A downloaded copy works without a connection. Visiting a hosted URL alone doesn't install an offline copy.

Choose an item or Pal to open the generator. Search English names or internal IDs, narrow items by category and filter Pals by variant and work suitability. Use the star to save favorites. Favorites and the latest 24 selections stay in local browser storage for this origin. File storage varies by browser and path. If storage is blocked, selections last for this tab only. Clearing site data removes them.

Choose **Commands** for the full list. Click an ID or **Copy command** to copy text. When clipboard access is blocked, copy the selected text manually. No command is sent. Paste one line into game chat as an authorized administrator, wait at least two seconds and check the effect before repeating. Prefer `@me` or use a unique online `@Name` without spaces.

| Example | Status on BUNYX-01 | Effect |
| --- | --- | --- |
| `!help` | Xbox verified | List available commands |
| `!give @me Wood 1000` | Xbox verified | Give items |
| `!pal.spawn @me SheepBall 50` | Xbox verified | Spawn a wild Lamball |
| `!xp @me 1000` | Xbox verified | Request XP away from others. Check nearby players and party effects |
| `!pal.give @me SheepBall 50` | Experimental, isolated world only | Request ownership with the separate palladium-give extension. Check free unlocked storage, ownership, reconnect and save persistence before retrying |

The owner confirmed the first four examples with unmodified Xbox clients, GH1 and Palladium 4.27.6 on Linux build 27199143. The badge describes the command, not every ID, quantity or target. The generator limits items to 1–9,999, levels to 1–100 and XP to 1–100,000. Actual game limits may be lower. Special forms and unused records are included for reference. The ownership selector restricts grants to 322 ordinary IDs. Only the game can check permissions, storage and delivery.

## Hosting

Upload **only the contents of this directory** to a static host with index.html at the root. For Cloudflare Pages Direct Upload, select this folder or its ZIP. For Pages Git integration use the repository root, no framework, no build command (or `exit 0`) and output directory `services/gaming/palworld/reference`. Publish all files together. No Functions, environment variables, login, API, mailbox, game files or database are needed. Never include server configuration or secrets. Anyone with the files can read this guide. Hosting it grants no game access.

The optional repository test runs with `python3 test-reference.py` from the parent folder using Playwright and Chromium. It fulfills static requests locally with the browser offline, checks five viewport widths and simulates clipboard success and denial. It does not exercise a live game.

## Sources and redistribution

The bundled catalogue contains 2,466 items from item build 24575825 and 753 Pal records including variants. Other source build numbers are unconfirmed. Illustrations are original SVG symbols shared across related entries. They do not reproduce official game art. Names and trademarks belong to their respective owners.

- [Palladium 4.27.6](https://github.com/argseby/Palladium/tree/2cdd24f8f0cfdd20f69f7cab873bb2f0e873d892/packages/shared/game-data) provides IDs, names and variants under [AGPL v3](license/README.md).
- [Palworld Pal Editor](https://github.com/KrisCris/Palworld-Pal-Editor/tree/1b400624d25259b2b6b51b52b9eb359b231128d1/src/palworld_pal_editor/assets) provides classifications, item properties and work values under [GPL v3](license/editor/README.md).
- [Palworld Paldex API](https://github.com/mlg404/palworld-paldex-api/blob/9d613332b69599a1ad70625fc3f74b2efac353fb/src/pals.json) provides historical partner names under [MIT](license/paldex/README.md).

BUNYX adapted the [archived dashboard and metadata](https://github.com/BUNYXcc/BUNYX-Docker/tree/86cad5fb0f2fc75402a4b0d34e726997f8b57aa3/services/gaming/palworld/paltools) on 2026-12-18. Retain all notices and provide access to the corresponding source including the archived catalog generators. GPL components retain GPL v3 under the section 13 combination provisions. The site includes editable source under AGPL v3.

To reproduce catalogue-v1.js from the pinned archive, run this from the repository root with the archive commit available. This is optional maintenance, never a hosting step.

```sh
git show 86cad5fb0f2fc75402a4b0d34e726997f8b57aa3:services/gaming/palworld/paltools/web/metadata.js |
python3 -c '
import json, re, sys
data = json.loads(sys.stdin.read().strip().removeprefix("window.PT_DATA=").rstrip(";"))
out = {k:data[k] for k in ("build","itemBuild","items","pals")}
special = r"^(?:boss_|gym_|raid_|predator_|summon_|police_|quest_|yakushimaboss)|_quest_|_oilrig$|_tower$"
for pal in out["pals"]:
    pal.pop("stats", None)
    pal.pop("skills", None)
    pal["eligible"] = pal["variant"] == "normal" and not re.search(special, pal["id"], re.I)
print("window.PT_DATA="+json.dumps(out, ensure_ascii=False, separators=(",",":"))+";")
' > catalogue-v1.js
cmp catalogue-v1.js services/gaming/palworld/reference/catalogue-v1.js
```
