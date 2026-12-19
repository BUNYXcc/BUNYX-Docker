# PalTools startup failure on BUNYX-01

**Live acceptance failed at `cf71046`.** Xbox gameplay worked, but even `!help` was silent. The owner's evidence includes 99/99 verified indices, a running UE4SS event loop and Lua preparation, zero bridge-event bytes, no PalTools audit log and no dashboard heartbeat. The working GH1 and Palladium 4.27.6 fallback remains the only owner-verified administration path. Leave the failed container and separately preserved fallback intact during investigation.

## Failure before the bridge

The baseline loads Palladium directly, publishes `bridge.ready`, then discovers AdminCommands and Bunyx via `Palladium/mods.list`. The old PalTools patch inserted a call **before** that publication, at line 3118 of the installed main script.

```lua
dofile(path_to_owned_lua)(CAPS, IMPL, world_pals, member, guid_hex, write_stats, stat_value, find_player_state)
```

[GH1's loader](https://github.com/CptCappi/ue4ss-linux-palworld/blob/9b25d9f68c5c927d5ca6cd5dec951fa006a31b3f/UE4SS/src/Mod/LuaMod.cpp#L1138-L1244) replaces both file functions. With one path argument and one returned factory, the Lua C stack after execution contains the path and factory. GH1 reports two return values. The chained call uses the first one, producing `attempt to call a string value`. Stock Lua returns the factory alone. Compilation and the earlier stock-Lua test missed this difference.

The [startup code](../../config/paltools/startup.lua) uses separate load, execute and type-checked install steps. It checks `present`, the message, grant and spawn manifest entries and implementations, and the six private helper functions at the injection point. The forward-declared `world_pals` has its implementation by then. Failure to install the optional owned adapter is traced separately so baseline chat can initialize.

The [patch](../../config/paltools/patch.py) verifies both upstream script hashes. It installs a small entrypoint before loading the complete patched `palladium.lua`. GH1's `loadfile` ignores its environment argument. The module and children now use text-only `load` with Palladium's inherited environment. This isolates global assignments but is not a security boundary for untrusted code. Presence and diagnostics are registered in `package.loaded` before discovery. The optional adapter supplies its existing preload factories. No new native hook or capability is registered.

The trial discovers only PalTools. Its exact command words win before built-in capability handling. The explicit owner policy gates grants, with the existing command cooldown exemption limited to that owner. Raw grants remain denied. XP uses the existing Bunyx helper. Polling runs on the existing 500 ms loop after framework dispatch. A guest-only permissions file cannot explain an empty event log before discovery. Do not loosen it.

[GH1 starts the main script after preparation](https://github.com/CptCappi/ue4ss-linux-palworld/blob/9b25d9f68c5c927d5ca6cd5dec951fa006a31b3f/UE4SS/src/Mod/LuaMod.cpp#L6274-L6362). Its [typed mod lookup](https://github.com/CptCappi/ue4ss-linux-palworld/blob/9b25d9f68c5c927d5ca6cd5dec951fa006a31b3f/UE4SS/src/UE4SSProgram.cpp#L3772-L3823) can warn during separate C++ and Lua passes. Neither the preparation line nor the later lookup warning establishes whether Lua returned successfully. UE4SSStatus is separate from the Palladium module list. Its warning remains unconfirmed. Do not add duplicate enable flags or change the loader to suppress it.

## Collect evidence without restarting the trial

On Debian, verify the name and image of the failed trial first. These commands only inspect the container and copy selected files into a private host directory. Do not publish raw logs, chat, identities, environment or keys. The old container has no startup log. New logs append across restarts of the same container and must be copied before removal.

```bash
set -euo pipefail
umask 077
trial=palworld-trial
docker inspect -f '{{.Id}} {{.Image}} {{.State.Status}}' "$trial"
evidence=$(mktemp -d "$HOME/paltools-evidence-XXXXXXXX")
wd=$(docker inspect -f '{{.Config.WorkingDir}}' "$trial")
test -n "$wd"
docker logs --timestamps --tail 5000 "$trial" > "$evidence/docker.log" 2>&1
docker cp "$trial:$wd/ue4ss/Mods/Palladium/Scripts" "$evidence/Scripts"
docker cp "$trial:$wd/ue4ss/Mods/Palladium/mods.list" "$evidence/mods.list"
docker cp "$trial:$wd/ue4ss/Mods/mods.txt" "$evidence/mods.txt"
for file in bridge-events.jsonl paltools-startup.log paltools.log; do
  docker cp "$trial:$wd/palladium-private/logs/$file" "$evidence/$file" || printf 'Unavailable %s\n' "$file"
done
wc -c "$evidence/bridge-events.jsonl"
sha256sum "$evidence/Scripts/"*.lua
printf 'Keep evidence private at %s\n' "$evidence"
```

## Read the new trial markers

Use the latest `shell.prepared` block in `palladium-private/logs/paltools-startup.log`. The first protected failure per stage includes a Lua traceback captured before stack unwinding. A syntax error in the entrypoint itself, native crash or unwritable log path can still prevent Lua diagnostics. Delayed hook registration may complete after the main script returns.

| Evidence | Interpretation and next check |
| --- | --- |
| Only `shell.prepared` | Check GH1's actual Scripts directory, mods.txt, main script permissions and loader execution. |
| `lua.entry`, `palladium.loading`, `dependencies.loading` | Inspect `bootstrap.failed` for file, require or capability errors. |
| `dependencies.ready`, `capabilities.ready`, `owned.ready` | Private dependencies resolved. Inspect `owned.failed` separately if present. |
| `bridge.initializing`, `framework.initializing` | Require a real `bridge.ready` event. Check the event file path and write permissions. |
| `modules.loading`, `module.loading ...`, `commands.ready` | Check mods.list and any `module.init.failed` or `module.failed`. A missing or malformed owner must refuse registration. |
| `dispatch.scheduling`, `palladium.returned`, `chat.registered`, `dispatch.tick` | Require the chat hook and a real loop tick. A return alone does not certify either. |
| `chat.received`, `command.dispatch` | First chat delivery and module command dispatch. For a grant check the audit and the in-game effect. Help alone need not create the grant audit. |
| `mailbox.disabled` | Expected for chat-only. With dashboard enabled require `mailbox.ready`, `mailbox.polled` and fresh status. Check the existing key mount privately if unavailable. |

## Regression evidence and remaining acceptance

Both [packaged test runners](../architecture.md#offline-checks) execute the [complete bootstrap test](../test-bootstrap.lua) in fresh Lua processes using the pinned scripts. It drives the actual registered chat callback, event queue, permission checks, command handlers, Palladium invocation and loop, with engine objects and scheduling simulated. It checks owner replies, guest denial, grant arguments and event records. The dashboard case redirects mailbox paths into a test directory. Fault cases cover an early dependency, invalid owner and broken adapter.

In the cloud, an additional Lua 5.4 C harness used GH1's result-count arithmetic with a local file loader. The working baseline and corrected script each emitted 2,909 event bytes in the synthetic sequence. The old patch failed at line 3118 with zero bytes. Byte counts vary with events. These results reproduce a specific regression offline. They do not prove that the live host has no other problem.

**Next approved isolated retest only.** Do not run the healthy-baseline migration sequence over an already failed trial. Preserve evidence and the separate fallback first. Use a fresh copied world with the same pins. Require the markers and bridge event, then test `!help`, `!give @me Wood 1000`, `!pal.spawn @me SheepBall 50` and `!xp @me 1000` in that order. Record replies and actual effects, verify guest denial, then save and reconnect on Xbox. Stop at the first discrepancy. Keep advanced operations and dashboard administration out of acceptance until baseline chat passes.
