# PalGift and XP incident · BUNYX-01

**Stop owned grants.** The 8869e8a Xbox test disconnected the player and terminated the dedicated server. Preserve the failed container, matching executable, crash reports and known-good Palladium fallback. The trial now disables PalGift by default. No replacement ownership path is claimed. The later XP test showed an explicit `/AdminPassword` prompt with no XP increase beforehand. Do not enter a password to troubleshoot or elevate anyone.

## What the crash establishes

Linux Palworld 1.1.0.106683, Steam build 27199143, GH1, Palladium 4.27.6. Docker recorded exit 0 and OOMKilled=false. GH1 recorded SIGSEGV, RIP 0x7ab9aec, fault 0x1675a3600, RDI 0x7ffe9781c28e, RSI 0x878838, RDX 5 and RAX 0x37. [GH1's handler](https://github.com/CptCappi/ue4ss-linux-palworld/blob/9b25d9f68c5c927d5ca6cd5dec951fa006a31b3f/UE4SS/src/main_linux.cpp#L113-L150) reports active recovery buffers. All four flags were zero, so it restores default handling and re-raises. The container exit status does not prove a clean game exit.

The entire 25-byte log was `1797658276 module.loaded` plus newline. The old module wrote only on load and caught Lua errors. It had no entry or success markers. This cannot establish whether dispatch, storage inspection, the RPC or verification ran. Lua protected calls cannot catch a native memory fault. The registers are from the faulting instruction, not necessarily the argument registers at function entry.

### Offline investigation only · restored fallback

The owner restored the working Palladium server and preserved the stopped experimental container. Leave both untouched. **No live reproduction, restart, trial, new capture or deployment is authorized.** The launch and recovery notes below describe the older layout. Their names and state checks do not describe the restored deployment. Do not run them now.

No matching core or crash stack is available. All six Unreal reports predate this run (latest 2026-12-18 20:27:06 MST). Their CallStack fields are empty. Exclude all six historical PCallStack traces.

#### Confirmed instruction

The owner identified a stripped x86-64 Linux EXEC, build ID `bbde46103d81d5b3`. The executable LOAD covers `[0x445e000, 0xbe70330)`. For this fixed mapping, RIP maps to file offset `0x425d000 + (0x7ab9aec - 0x445e000) = 0x78b8aec`. Independent decoding of the supplied bytes gave the following sequence in AT&T syntax.

```asm
7ab9aec  mov  (%r15),%rax
7ab9aef  mov  %r15,%rdi
7ab9af2  mov  %r12,%rsi
7ab9af5  mov  %rbp,%rcx
7ab9af8  call *0x10(%rax)
7ab9afb  mov  %rbx,%rdi
7ab9afe  call 0xbe6d6d0
```

The first instruction faulted while reading eight bytes. The aligned fault address implies `r15 = 0x1675a3600` for this access. The failed load left the previous RAX value (0x37) in the signal context. Neither the following indirect call nor the subsequent free@plt ran on this path. The nearest exported LZ4 label does not identify the containing function.

Under the System V AMD64 ABI the following instructions would pass R15 as first argument, R12 as second, leave RDX at 5 and pass RBP as fourth. This resembles dispatch through a table at the start of a receiver. The observed RDI and RSI would both be overwritten. There is no proof of the receiver type, how it became unreadable, or which Lua operation led here. Do not infer a stale UObject, FName corruption, an allocator fault or RPC entry from this alone.

#### Candidate to check against earlier instructions

One possible explanation is a fault while formatting or reporting another event. GH1's [output device model](https://github.com/CptCappi/ue4ss-linux-palworld/blob/9b25d9f68c5c927d5ca6cd5dec951fa006a31b3f/deps/first/Unreal/include/Unreal/FOutputDevice.hpp#L31-L40) has a virtual destructor followed by Serialize. A typical Linux C++ layout with two destructor entries places the next virtual at +0x10. [Verbosity 5](https://github.com/CptCappi/ue4ss-linux-palworld/blob/9b25d9f68c5c927d5ca6cd5dec951fa006a31b3f/deps/first/Unreal/include/Unreal/LogVerbosity.hpp) corresponds to Log. The [formatting helper](https://github.com/CptCappi/ue4ss-linux-palworld/blob/9b25d9f68c5c927d5ca6cd5dec951fa006a31b3f/deps/first/Unreal/include/Unreal/Core/Misc/VarargsHelper.hpp) tries 512 characters on the stack, grows on the heap if needed, serializes and frees the optional buffer. The 0x4f8 stack cleanup and free are consistent with that pattern. A small offline GCC model also generated a +0x10 indirect call for this layout. Many unrelated classes share it. GH1's model does not establish the shipping game's layout.

Look for a formatting loop, buffer length check, terminator store, and allocation retry before the fault. If the prior code instead loads R15 from an unrelated structure or uses a different buffer path, reconsider this hypothesis. Even an identified logging routine would leave the original caller unresolved.

#### Reconstruct the preceding block without executing the game

Use only an existing offline copy. This Bash sequence verifies the exact binary and extracts the unwind range containing RIP. Keep the disassembly private. It writes no files and never starts the executable.

```bash
set -euo pipefail
read -r -p 'Offline executable path: ' exe
echo "1edd65d584300e0b57005d2191e875d7cb6d9e6db387b37093b0d6556c3b94e0  $exe" | sha256sum -c -
readelf -n "$exe" | grep -i 'Build ID: bbde46103d81d5b3'
test "$(od -An -tx1 -j $((0x78b8aec)) -N3 "$exe" | tr -d '[:space:]')" = 498b07
bounds=$(LC_ALL=C readelf -wf "$exe" | python3 -c '
import re, sys
pc = 0x7ab9aec
ranges = set()
for line in sys.stdin:
    m = re.search(r"\bFDE\b.*\bpc=([0-9a-fA-F]+)\.\.([0-9a-fA-F]+)", line)
    if m:
        start, end = (int(v, 16) for v in m.groups())
        if start <= pc < end:
            ranges.add((start, end))
if len(ranges) != 1:
    sys.exit("No unique covering FDE. Stop and check unwind data or matching symbols.")
start, end = ranges.pop()
print(hex(start), hex(end))
')
read -r start end <<< "$bounds"
printf 'Covering FDE [%s, %s)\n' "$start" "$end"
objdump -dC --start-address="$start" --stop-address="$end" "$exe"
```

Trace each predecessor reaching 0x7ab9aec back to its last write to R15, including R15D, conditional moves and stack reloads. If R15 was copied from entry RDI, follow the first argument back to candidate callers. If it was loaded from memory, identify the base and field offset. Check which instructions supply R12, RBP and EDX. The unwind range can cover only a fragment. Avoid decoding backwards from an arbitrary byte offset on x86. Static callers alone cannot establish the executed path. The cloud workspace has the supplied instruction bytes only.

## Native path under investigation

- [GH1 scheduling](https://github.com/CptCappi/ue4ss-linux-palworld/blob/9b25d9f68c5c927d5ca6cd5dec951fa006a31b3f/UE4SS/src/Mod/LuaMod.cpp#L4505-L4588) enqueues via EngineTick or ProcessEvent. Queue return does not establish callback execution. The timer schedules a second callback. Only plain Lua IDs and values cross that boundary. Re-resolve the player each time.
- [UObject IsValid](https://github.com/CptCappi/ue4ss-linux-palworld/blob/9b25d9f68c5c927d5ca6cd5dec951fa006a31b3f/UE4SS/include/LuaType/LuaUObject.hpp#L794-L807) checks pointer, object map and reachability. This itself touches native state and cannot prove a nested struct, array, class or method layout. Player lookup resembles working XP. Storage, FindEmptySlot, party container and indexed slot traversal add distinct failure points. [GetContainer argument copying](https://github.com/CptCappi/ue4ss-linux-palworld/blob/9b25d9f68c5c927d5ca6cd5dec951fa006a31b3f/UE4SS/src/LuaType/LuaUObject.cpp#L778-L806) can call CopyCompleteValue before the spawn request.
- The [SDK](https://github.com/skript023/Palworld-SDK/blob/16063fcf300da6cfc1e52c7555819382915229e9/SDK/Pal_classes.hpp) declares a void RequestSpawnMonsterForPlayer with const FName reference, count and level. [FName(string)](https://github.com/CptCappi/ue4ss-linux-palworld/blob/9b25d9f68c5c927d5ca6cd5dec951fa006a31b3f/UE4SS/src/LuaType/LuaFName.cpp#L50-L97) defaults to FNAME_Add. [GH1](https://github.com/CptCappi/ue4ss-linux-palworld/blob/9b25d9f68c5c927d5ca6cd5dec951fa006a31b3f/UE4SS/src/LuaType/LuaUObject.cpp#L157-L278) walks reflected parameters, handles non-const out parameters specially and writes by offset. [NameProperty](https://github.com/CptCappi/ue4ss-linux-palworld/blob/9b25d9f68c5c927d5ca6cd5dec951fa006a31b3f/UE4SS/src/LuaType/LuaUObject.cpp#L1672-L1694) copies the local FName value. No raw reference pointer is supplied by Lua. The actual Linux property flags, sizes, offsets and authority requirements remain unverified. The call marker covers conversion, ProcessEvent and return processing. Native frames are needed to distinguish them. A returned void request does not prove delivery.
- No supported direct grant was found in pinned Palladium. PalCaptureSuccess expects live player and monster actors. Debug_CaptureNewMonster_ToServer is a debug RPC. Neither declaration establishes safe ownership, replication or persistence. Palladium's main.lua also warns against capture-event hooks on dedicated servers. The existing wild spawn and normal in-game sphere capture remain separate actions. No automatic capture, alternative RPC, retry or slot manipulation was added.

## XP authentication investigation

The XP files at a0f5250 and 8869e8a and the extracted baseline and give modules all hash to SHA256 `fb89870ecbc842b9c3daa87a207b1163ad65c3f7f4cbb9ef37bd1ce2af3ba394`. The added allowlist entry does not change the XP node. [Palladium chat](https://github.com/argseby/Palladium/blob/2cdd24f8f0cfdd20f69f7cab873bb2f0e873d892/mods/Palladium/Scripts/framework.lua#L1279-L1333) resolves the sender and bunyx.xp before calling the handler. Its denial says “You are not allowed to use that.” EnterChat_Receive observes chat and publishes an event. It does not suppress the game's own processing. The Lua path contains no slash-command forwarding, password request or native login. The existing handler uses PalUtility.GiveExpToAroundPlayerCharacter(world, location, 100.0, amount, true), then player.message through SendSystemToPlayerChat. The SDK has no explicit admin argument here. That cannot exclude an internal check, a parallel native chat handler or another source of the prompt.

With PalGift off, use a fresh ordinary Xbox session for the allowlisted owner, away from others. Record XP, party, server time and exact prompt timing. Check !help first. Wait over two seconds. Enter only `!xp @me 1000` once in normal chat. Stop on a prompt. Never type credentials. Correlate private bridge-events.jsonl player.chat, logs/xp.log, game logs and visible effects. Compare against the original fallback only during a separately approved isolated test with the same build and no prior native login.

| Last evidence | Interpretation |
| --- | --- |
| No player.chat | Check input route, hook readiness and game handling before attributing this to Lua. |
| Chat but no command.authorized | Check throttling, parsed target, effective sender and node, module registration and log writability. |
| command.authorized but no game.enter | Check validation and queue delivery. |
| game.enter without before GiveExpToAroundPlayerCharacter | Check active recipient, proximity, utility and world. |
| before without after, or award.error | Investigate native call or Lua exception using matching timestamps. |
| after plus before/after reply | Request returned and feedback was submitted. Neither proves an XP change or excludes asynchronous native processing. |

No native administrator requirement has been established. Never change AdminPassword, loosen permissions or auto-authenticate to make this test pass.

## Historical trial procedure · suspended

First exhaust the stopped evidence. Do not restart the failed image. Only after separate approval, choose a **single** stage on a disposable, backed-up isolated world. No stage is safe for production. Even reads can fault and flushing every slot can stall a tick. Use one tester, one request, no concurrent inventory activity. Keep the preserved fallback, original world and historical evidence untouched.

| PALGIFT_TRACE | Last operation permitted |
| --- | --- |
| off (default) | XP diagnostics only. Valid PalGift inputs return disabled before player lookup. |
| player | Resolve player, controller and pawn |
| capacity | Check personal storage owner, box and free unlocked slot |
| inventory | Also read party and box slot snapshots |
| fname | Also resolve the request method and construct FName, without calling the RPC |
| request | Hazardous. Original one-shot request and delayed ownership verification. Do not enable while investigating earlier stages. Requires explicit separate approval and a disposable save. |

Any future diagnostic trial needs an updated container inventory and a separate approved plan to preserve its private logs. The logs survive process exit until container removal. Each PalGift operation flushes to the container file before and after. No fsync guarantee against power loss. Check command.enter, queue and game callback markers, read.KEY versus call.KEY, slot context, FName, delay, verification and reply. A missing after marker narrows the synchronous interval. A completed marker cannot rule out a later asynchronous fault. If only module.loaded appears, correlate bridge.ready, player.chat and framework dispatch before blaming the RPC. Stop on a crash, uncertain delivery or unexpected authorization. No automatic stage escalation.

## Prepare without downtime

Run only during an approved test, in Bash on Debian from the updated `services/gaming/palworld`. Use the existing Docker context with permission to read the private lab and preserve ownership. This procedure expects the failed 8869e8a PalGift trial named `palworld-trial`, the working fallback stopped as `palworld-palladium-hold` and the original `palworld` stopped. Check names locally first. If they differ, identify the actual containers and their volumes before proceeding. Do not use the generic fresh-install or original-container rollback instructions here.

```bash
set -euo pipefail
umask 077
docker ps -a --filter name=palworld --format '{{.Names}} {{.Status}}'
hold=palworld-palladium-hold
test "$(docker inspect -f '{{.State.Status}}' palworld)" = exited
test "$(docker inspect -f '{{.State.Status}}' "$hold")" = exited
test "$(docker inspect -f '{{.HostConfig.AutoRemove}}' palworld-trial)" = false
test "$(docker inspect -f '{{.State.Status}}' palworld-trial)" = exited
! docker container inspect palworld-give-evidence >/dev/null 2>&1 || exit 1
volume_of() {
  docker inspect -f '{{range .Mounts}}{{if eq .Destination "/palworld"}}{{.Name}}{{end}}{{end}}' "$1"
}
world_of() {
  docker volume inspect -f '{{.Options.device}}' "$(volume_of "$1")"
}
route_of() {
  docker inspect -f '{{json .HostConfig.PortBindings}} {{range $n, $_ := .NetworkSettings.Networks}}{{$n}} {{end}}' "$1"
}
server=$(realpath -e "$(world_of palworld-trial)")
lab=$(dirname "$server")
test "$server" = "$lab/server"
test "$(basename "$lab")" = "$(volume_of palworld-trial)"
test -d "$server/Pal/Saved/SaveGames"
test ! "$server" -ef "$(world_of "$hold")"
test ! "$server" -ef "$(world_of palworld)"
test "$(route_of palworld-trial)" = "$(route_of "$hold")"
test "$(route_of palworld)" = "$(route_of "$hold")"
test -s "$lab/module/.env"
grep -E '"buildid"[[:space:]]+"27199143"' "$server/steamapps/appmanifest_2394010.acf"
df -h "$lab" "$(docker info -f '{{.DockerRootDir}}')"
du -sh "$server/Pal/Saved"
run=$(mktemp -d "$lab/give-XXXXXXXX")
printf 'Retain this recovery path %s\n' "$run"
docker inspect -f '{{.Id}} {{.Image}}' "$hold" > "$run/fallback.id"
docker inspect -f '{{.Id}} {{.Image}}' palworld-trial > "$run/failed.id"
route_of "$hold" > "$run/route"
cp -a app.yaml config overrides trial.sh palladium "$run/"
sed -E '/^(PALTOOLS_|PALWORLD_TRIAL_|PALWORLD_PALLADIUM_ADMINS=)/d' "$lab/module/.env" > "$run/.env"
docker inspect -f '{{range .Config.Env}}{{if eq (index (split . "=") 0) "PALWORLD_PALLADIUM_ADMINS"}}{{println .}}{{end}}{{end}}' "$hold" >> "$run/.env"
grep -Eq '^PALWORLD_PALLADIUM_ADMINS=[[:xdigit:]]{32}(,[[:xdigit:]]{32})*$' "$run/.env"
cd "$run"
docker image tag "$(docker inspect -f '{{.Image}}' palworld-trial)" "bunyx-palladium-give:failed-$(basename "$run")"
docker build --target palladium-give -t bunyx-palladium-give:local config
docker run --rm -i --network none --user steam --entrypoint python3 bunyx-palladium-give:local - < config/check-loader.py
```

Confirm the private environment still matches the trial passwords, Debian IDs and gameplay settings. Never paste it into logs. Ensure free space for a save archive, build layers and logs. No game installation copy is made. Restrict gameplay to testers. Do not continue if the failed trial is running.

## Reuse the isolated volume

```bash
test "$(docker inspect -f '{{.Id}} {{.Image}}' palworld-trial)" = "$(cat "$run/failed.id")"
test "$(docker inspect -f '{{.State.Status}}' palworld-trial)" = exited
docker rename palworld-trial palworld-give-evidence
docker logs --tail 5000 palworld-give-evidence > "$run/failed.log" 2>&1
tar -C "$server" -czf "$run/before-give.tar.gz" Pal/Saved
tar -C "$server" -dzf "$run/before-give.tar.gz" Pal/Saved
export COMPOSE_PROJECT_NAME=$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' palworld-give-evidence)
test -n "$COMPOSE_PROJECT_NAME"
unset COMPOSE_REMOVE_ORPHANS
PALGIFT_TRACE=off bash trial.sh palladium-give "$lab"
test "$(volume_of palworld-trial)" = "$(basename "$lab")"
test "$(route_of palworld-trial)" = "$(cat "$run/route")"
test "$(docker inspect -f '{{.Image}}' palworld-trial)" = "$(docker image inspect -f '{{.Id}}' bunyx-palladium-give:local)"
docker inspect -f '{{.HostConfig.Memory}} {{.HostConfig.MemoryReservation}} {{.HostConfig.MemorySwap}} {{.HostConfig.NanoCpus}}' palworld-trial
docker port palworld-trial
docker stats --no-stream palworld-trial
```

Expect `8589934592 4294967296 8589934592 3000000000` and the same private UDP mappings. No other container may run against this test volume. The stopped evidence container retains its filesystem and refers to the reused world. The archive preserves its pre-test save. Never run Compose cleanup or orphan removal. Keep the original and fallback volumes separate.

## Diagnostic check

After initialization, check the private markers. The module log indicates file execution. The launcher above selects XP diagnostics only. For an approved non-writing stage substitute its exact value for off at launch. Only in that stage enter `!pal.give @me SheepBall 50` once. Expect the diagnostic stop response and zero changes. Never reuse the crashed process.

```bash
docker exec -u steam palworld-trial bash -ec '
  cat ue4ss/Mods/Palladium/mods.list
  grep module.loaded palladium-private/logs/palgift.log
  grep -q bridge.ready palladium-private/logs/bridge-events.jsonl
  grep -q EnterChat_Receive palladium-private/logs/bridge-events.jsonl
'
```

Do not resume acceptance until the fault is identified. A future fix still requires guest denial, full-box rejection, verified ownership and persistence through reconnect and restart, with no extra wild spawn. No other commands until then.

## Return to the known-good Palladium container

Use this after the evidence container has been renamed, including if launch failed. In a fresh shell set `run` to the printed recovery path. Keep diagnostic files private. This restores the preserved fallback's own world without transferring any trial changes.

```bash
set -euo pipefail
umask 077
cd "${run:?Set the printed recovery path}"
lab=$(dirname "$run")
test "$(docker inspect -f '{{.State.Status}}' palworld)" = exited
test "$(docker inspect -f '{{.Id}} {{.Image}}' palworld-palladium-hold)" = "$(cat fallback.id)"
test "$(docker inspect -f '{{.Id}} {{.Image}}' palworld-give-evidence)" = "$(cat failed.id)"
test "$(docker inspect -f '{{.State.Status}}' palworld-give-evidence)" = exited
if docker container inspect palworld-trial >/dev/null 2>&1; then
  test "$(docker inspect -f '{{.Image}}' palworld-trial)" = "$(docker image inspect -f '{{.Id}}' bunyx-palladium-give:local)"
  test "$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/palworld"}}{{.Name}}{{end}}{{end}}' palworld-trial)" = "$(basename "$lab")"
  if test "$(docker inspect -f '{{.State.Running}}' palworld-trial)" = true; then
    docker stop -t 120 palworld-trial
  fi
  docker logs --tail 5000 palworld-trial > "$run/give.log" 2>&1
  docker rename palworld-trial "palworld-give-$(basename "$run")"
fi
docker rename palworld-palladium-hold palworld-trial
docker start palworld-trial
test "$(docker inspect -f '{{.Id}} {{.Image}}' palworld-trial)" = "$(cat fallback.id)"
docker port palworld-trial
docker stats --no-stream palworld-trial
```

Confirm the fallback world, backups and Xbox reconnection. Keep XP under review. Keep the old trial and evidence stopped. The original `palworld` stays stopped.

## Offline validation

From the module root with Docker and Lua 5.4, run the following on a test builder. Each runner extracts only scripts and uses engine doubles. It never boots Palworld.

```bash
docker build --target palladium -t palladium-check:baseline config
docker build --target palladium-give -t palladium-check:give config
bash palladium/test.sh palladium-check:baseline
bash palladium/test.sh palladium-check:give give
python3 -B validate.py
```

The new Lua module is AGPL-3.0-only. Supply corresponding source, including the pinned [Palladium release source](https://github.com/argseby/Palladium/tree/2cdd24f8f0cfdd20f69f7cab873bb2f0e873d892), module and build scripts, to trial participants. Exclude credentials and game data.
