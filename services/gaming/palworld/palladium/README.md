# Palladium administration baseline

**Owner-confirmed on BUNYX-01** — Linux v1.1.0.106683 build 27199143, GH1, Palladium 4.27.6, unmodified Xbox gameplay over NetBird UDP, PlayerUId authorization, `!help`, `!give @me Wood 1000`, `!pal.spawn @me SheepBall 50` and `!xp @me 1000`. Keep this build as the fallback for the [one-command extension](give/README.md). Both use the same dispatcher, administrator IDs, two-second throttle and XP ceiling.

For fresh verification use the [isolated trial procedure](../troubleshooting/README.md) with an unmodified Xbox client and a disposable copy of the world. Keep the known-good GH1 loader-only configuration available for rollback. Do not load dkoz AdminCommands alongside Palladium.

The [Unraid report](https://github.com/BlackBookOfficial/ue4ss-linux-palworld/issues/20#issuecomment-7857219153) came from a tester of the GH1 developer's build. The tester reported Palladium 4.27.6, its AdminCommands module and a successful LAN `!help` response. The report does not identify the module revision or establish Xbox access, grants or long-term stability. This trial pairs [Palladium 4.27.6](https://github.com/argseby/Palladium/tree/2cdd24f8f0cfdd20f69f7cab873bb2f0e873d892/mods/Palladium) with the [AdminCommands 1.0.1 example](https://github.com/argseby/Palladium/blob/2cdd24f8f0cfdd20f69f7cab873bb2f0e873d892/examples/lua/AdminCommands/mod.lua) at the same commit and a local XP command.

**Later Xbox trial** — The owned grant crashed the process and XP prompted for native admin authentication. Keep the fallback. Do not enter credentials to troubleshoot. See [diagnostics](give/README.md).

## Authorize only trusted players

With the intended admin online in a working loader-only trial, query the private REST endpoint through the container. Use the original container name `palworld` instead if the player is connected there. Run this on the Docker host and keep the output private.

```bash
docker exec palworld-trial sh -c 'rest-cli players --no-flush-log | jq -r ".players[] | [.name, .playerId] | @tsv"'
```

Verify identity independently before assigning access. In the module's private `.env`, set `PALWORLD_PALLADIUM_ADMINS` to the trusted players' 32-digit hexadecimal `playerId` values in uppercase, comma-separated without spaces. Do not use a gamertag, platform `userId`, or the all-zero ID. Recreate the trial after edits. The built-in `/AdminPassword` command is separate from Palladium's permission checks. Never send secrets in chat.

## Commands to test

Use one line at a time. Wait at least two seconds between commands, then check the effect before retrying. Replace Alex with an online player's unique, single-word name. Prefer `@me` when names are ambiguous. The [chat parser](https://github.com/argseby/Palladium/blob/2cdd24f8f0cfdd20f69f7cab873bb2f0e873d892/mods/Palladium/Scripts/framework.lua) can silently drop rapid commands. Chat messages and event files may contain command text.

| Chat input | Permission | Check |
| --- | --- | --- |
| `!help` | Available to all | Lists permitted commands. A guest may see “Nothing is enabled for you.” |
| `!give @me Wood 1` | `admincommands.give` | Inventory increases by one Wood. |
| `!give @Alex PalSphere 2` | `admincommands.give` | Alex receives two Pal Spheres. |
| `!pal.spawn @me SheepBall 1` | `pal.spawn` | A level 1 Lamball appears near the caller. |
| `!pal.spawn @Alex NegativeKoala 5` | `pal.spawn` | A level 5 Depresso appears near Alex. |
| `!xp @me 100` or `!xp @Alex 100` | `bunyx.xp` | Check the isolated recipient's XP before and after, including their party. |

Use exact [item IDs](https://github.com/argseby/Palladium/blob/2cdd24f8f0cfdd20f69f7cab873bb2f0e873d892/packages/shared/game-data/items.json) and [species IDs](https://github.com/argseby/Palladium/blob/2cdd24f8f0cfdd20f69f7cab873bb2f0e873d892/mods/Palladium/Scripts/generated/capabilities.lua). In this revision the name Lamball maps to a quest variant, so use `SheepBall`. The [spawn handler](https://github.com/argseby/Palladium/blob/2cdd24f8f0cfdd20f69f7cab873bb2f0e873d892/mods/Palladium/Scripts/main.lua#L2106-L2164) places an NPC in the world. It does not add a Pal to the party or guarantee capture. The item handler may report success when inventory readback is unavailable.

XP uses an area-based game function around the selected player. Test alone with no bystanders. Do not assume exclusive delivery or repeat a grant solely because a chat reply is missing.

## Watch for the previous stall

Palladium [registers each native hook once](https://github.com/argseby/Palladium/blob/2cdd24f8f0cfdd20f69f7cab873bb2f0e873d892/mods/Palladium/Scripts/main.lua#L3592-L3629), bounds registration attempts and queues chat dispatch. It avoids the dkoz blueprint hooks. Both implementations still use the chat and character initialization hooks. Palladium also [retries a missing PlayerState after 50 ms](https://github.com/argseby/Palladium/blob/2cdd24f8f0cfdd20f69f7cab873bb2f0e873d892/mods/Palladium/Scripts/main.lua#L655-L665) without an explicit retry cap. Test idle, first join and first command separately. Record which stage first stops draining UDP. Switching frameworks alone cannot rule out a shared hook problem.

## Xbox acceptance checks

1. Confirm `v4.27.6 loaded`, the expected modules and the `EnterChat_Receive` hook in the private logs. Check for `LoopAsync unavailable`, hook failures or permission warnings before attempting grants.
2. Join over the existing NetBird route as an unlisted player. Confirm `!help` responds and all three grant commands are denied without any change in inventory, world or XP. A silent chat window alone does not establish denial.
3. Repeat with the allowlisted admin. Verify the actual effects, keep moving and exchanging chat, then reconnect. Test a second recipient separately. If an Xbox cannot send the command as typed, distinguish a PC admin serving an Xbox player from an Xbox admin issuing it.
4. Check the [UDP stall diagnostics](../admin/README.md#dkoz-udp-stall) throughout. If the queue grows persistently, joins stop or the world stops advancing, preserve logs and return to loader-only on the copied world. Never transfer test rewards back to the live save.

## Isolation and offline checks

The `palladium` target inherits the unchanged native GH1 loader. UE4SS enables only Palladium. Its explicit `mods.list` loads the upstream AdminCommands example and Bunyx XP module. The similarly named dkoz UE4SS mod is absent. No panel, additional listener or client extension is installed.

At each start the steam account writes a deny-all guest group and three exact per-player grants from `PALWORLD_PALLADIUM_ADMINS`. Blank disables all grants. Malformed and all-zero IDs fail startup. To revoke access, remove the ID from the private environment file and recreate the trial. No permission wildcard is granted. The local bridge queue, audit logs and mod state stay in the container outside the save volume. Collect diagnostics before removing it. Keep Docker access restricted since the file bridge accepts local actions.

The custom XP module accepts integer amounts from 1 through 100000. It resolves characters on the game thread, requests a one-metre radius and cancels if it finds another active player within two metres. This does not guarantee single-player delivery. Verify XP and party changes on the copy.

To exercise the real module discovery, permission resolution and command parser with mocked engine calls, run these commands from the Palworld module with Docker, Bash and Lua 5.4 installed. They start no game and publish no ports.

```bash
docker build --target palladium -t bunyx-palladium-check:local config
bash palladium/test.sh bunyx-palladium-check:local
```

The cloud fixture checked guest refusals, allowlisted dispatch, denial of unrelated actions and cancellation near another player. The game engine still has to confirm the actual effects.
