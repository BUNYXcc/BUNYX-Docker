# Palworld administrator commands

Use the [Palladium command reference](../palladium/README.md) for the working BUNYX-01 deployment. For trial-only aliases, capture, editing, technology, base reports and search see [BUNYX PalTools](../paltools/README.md#play-and-administer). Neither uses the slash-command password for authorization.

Use in-game chat on an unmodified client. For a trusted administrator enter `/AdminPassword <admin-password>` as a slash command. Substitute the secret locally, never in ordinary chat or screenshots. A keyboard-capable PC admin can manage a session with Xbox players. Console chat input, filtering, platform IDs and command delivery need separate testing.

## Built-in commands

[Pocketpair's command list](https://docs.palworldgame.com/settings-and-operation/commands) uses SteamID for some targets. Check `/ShowPlayers` first. Do not substitute a gamertag or assume those commands accept every Xbox identifier. Angle brackets denote required values and square brackets optional ones.

| Command | Effect |
| --- | --- |
| `/AdminPassword <password>` | Authenticate the current player |
| `/Info`, `/ShowPlayers` | Inspect the server or connected players |
| `/Save` | Write the world to disk |
| `/Broadcast <message>` | Notify everyone |
| `/Shutdown [seconds] [message]` | Schedule shutdown, for example `/Shutdown 60 Maintenance` |
| `/DoExit` | Force exit with possible loss of changes |
| `/KickPlayer <SteamID>` | Disconnect a player |
| `/BanPlayer <SteamID>`, `/UnBanPlayer <SteamID>` | Apply or remove a game ban |
| `/TeleportToPlayer <SteamID>`, `/TeleportToMe <SteamID>` | Visit a player or bring them to you |
| `/ToggleSpectate` | Toggle spectator mode |
| `/DestroyPlayerBuilding <PlayerUID or UserId>` | Destroy the owner's buildings. Back up and double-check identity first. |

Docker can restart a server after an in-game shutdown. Use Compose stop for maintenance.

## dkoz UDP stall

**Keep the dkoz `admin` target off the live world.** GH1 alone reached the event loop with 99/99 indices verified and supported Xbox play. With dkoz active the server registered `EnterChat_Receive`, then stopped draining UDP traffic. The receive queue reached 238,336 bytes while the container stayed up. Returning to loader-only immediately restored connectivity. This is a separate incident from the older loader abort. It implicates the dkoz integration but does not identify a particular hook.

The [mod entrypoint](https://github.com/dkoz/AdminCommands/blob/22ffb3916caa696f5246079bffdd4316b4ec5661/AdminCommands/Scripts/main.lua#L23-L38) defers registration by one second. Chat registers first, followed by character initialization, spawn, death, hit and blueprint hooks. The chat registration line alone shows neither a chat invocation nor completion of the remaining registrations. GH1's [delayed actions](https://github.com/CptCappi/ue4ss-linux-palworld/blob/9b25d9f68c5c927d5ca6cd5dec951fa006a31b3f/UE4SS/src/Mod/LuaMod.cpp#L7578-L7595) and [native callbacks](https://github.com/CptCappi/ue4ss-linux-palworld/blob/9b25d9f68c5c927d5ca6cd5dec951fa006a31b3f/UE4SS/src/Mod/LuaMod.cpp#L142-L146) share a Lua mutex. A long callback could block game progress. Proving a deadlock would require thread evidence.

If the symptom recurs on an [isolated trial](../troubleshooting/README.md), record the last successful hook and any `DelayedAction` errors. Compare queue samples during the same join attempt on loader-only and on the affected trial. This reads kernel counters for the two container ports without capturing packet contents.

```bash
docker exec -i palworld-trial python3 - <<'PY'
import os, time
from pathlib import Path

ports = {int(os.environ[key]) for key in ("PORT", "QUERY_PORT")}
for _ in range(5):
    for table in (Path("/proc/net/udp"), Path("/proc/net/udp6")):
        if not table.exists():
            continue
        for line in table.read_text().splitlines()[1:]:
            fields = line.split()
            port = int(fields[1].split(":")[1], 16)
            if port in ports:
                rx = int(fields[4].split(":")[1], 16)
                print(time.strftime("%T"), table.name, port, "rx_bytes", rx, "drops", fields[-1], flush=True)
    time.sleep(1)
PY
docker stats --no-stream palworld-trial
```

If the queue stays full or drops rise, capture logs, stop the trial and return to the known-good loader. Keep the UDP ports, NetBird route and socket buffers unchanged. For a developer reproduction on a disposable copy, distinguish idle, first join and first chat. If registration stalls, instrument each registration before and after it returns. If only joins stall, inspect [the character initialization retry](https://github.com/dkoz/AdminCommands/blob/22ffb3916caa696f5246079bffdd4316b4ec5661/AdminCommands/Scripts/libs/logic.lua#L51-L58), which reschedules every 50 ms without a retry limit while PlayerState is unavailable. Neither path has been confirmed as the cause.

## dkoz AdminCommands reference only

These examples apply only to the dkoz build. Their command effects on 1.1.0.106683 and Xbox input remain unverified.

The pinned [handler](https://github.com/dkoz/AdminCommands/blob/22ffb3916caa696f5246079bffdd4316b4ec5661/AdminCommands/Scripts/libs/handler.lua) and [guide](https://github.com/dkoz/AdminCommands/blob/22ffb3916caa696f5246079bffdd4316b4ec5661/GUIDES.md) use `!` chat commands. They may be visible to others. The mod checks the controller admin flag or its own UID list. This build removes the sample bypass UID and disables chat and command logging in the mod. Never pass credentials with `!`. Only `!help`, `!time` and `!unstuck` should work without admin privileges.

Start with an empty inventory slot and room for a Pal. Run one line at a time on a test world. Replace Alex with a connected player's exact unambiguous name. Check the recipient before granting more.

```text
!giveme Wood:10 Stone:10
!give Alex Katana:1 PalSphere_Mega:10
!giveme Baked_Berries:10 Shield_SF:1
!spawn NegativeKoala 10
!catch SheepBall 5
!catch KingAlpaca_Ice 15
!exp 100
!exp Alex 100
```

The [item table](https://github.com/dkoz/AdminCommands/blob/22ffb3916caa696f5246079bffdd4316b4ec5661/AdminCommands/Scripts/enums/itemdata.lua) maps these IDs to Wood, Stone, Katana, Mega Sphere, Baked Berries and Advanced Shield respectively. The [Pal table](https://github.com/dkoz/AdminCommands/blob/22ffb3916caa696f5246079bffdd4316b4ec5661/AdminCommands/Scripts/enums/paldata.lua) maps NegativeKoala to Depresso, SheepBall to Lamball and KingAlpaca_Ice to Kingpaca Cryst. Preserve case. These are mod lookup keys, not guaranteed current game assets. `!spawn` creates a wild encounter. `!catch` attempts capture for the issuing admin. No direct grant to another player's party is documented.

| Command | Effect |
| --- | --- |
| `!giveme <ID>:<count> [ID:count ...]` | Give yourself one or several stacks |
| `!give <player> <ID>:<count> [ID:count ...]` | Grant items to another player. A single stack without a name targets self. Use `!giveme` for multiple self grants. |
| `!exp [player] <amount>`, `!giveexp <amount>` | Grant XP. The alias targets self only. |
| `!spawn <PalID> <level> [true] [x,y,z]`, `!catch <PalID> <level> [true] [x,y,z]` | Spawn or acquire a Pal. Optional true requests shiny, for example `!spawn NegativeKoala 10 true`. |
| `!spawnboss [name]` | List configured bosses or spawn one |
| `!announce <message>`, `!settime <hour>` | Broadcast or set the hour from 0 to 23 |
| `!getpos [player]`, `!goto <player>`, `!goto <x> <y> <z>` | Read coordinates or teleport |
| `!bring <player>`, `!bringall` | Move one or all other players to you |
| `!freeze <player>`, `!unfreeze <player>` | Restrict or restore movement |
| `!fly enable`, `!fly disable`, `!god on`, `!god off` | Toggle your flight or invincibility |
| `!kick <player> [reason]`, `!slay <player>` | Disconnect or kill the target |
| `!ban <player> [reason]`, `!unban <UID>` | Manage the separate mod ban list. Disabling the mod removes enforcement. |
| `!destroybase <x,y,z>`, `!destroynearestbase` | Destroy a base near coordinates or the nearest base |
| `!admingun on`, `!admingun off` | Shooting a Palbox in this mode destroys its base. Disable immediately after use. |
| `!help`, `!time`, `!unstuck` | Player help, current time or recovery from a stuck position |

Save and take an offline backup before destructive actions. If a command fails, check auth, build compatibility and loader logs before retrying to avoid duplicate grants.
