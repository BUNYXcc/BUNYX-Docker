# One owned Pal grant on the isolated BUNYX-01 world

**Keep the working `palladium` fallback.** The owner verified GH1, Palladium 4.27.6, Xbox play, help, item grants, wild spawns and XP on Linux build 27199143. The separate `palladium-give` target adds one sibling module and the deny-by-default `palgift.give` node for the same allowlisted IDs. The new grant has passed offline simulation only. No further commands until live Xbox acceptance.

| Input | Effect to verify |
| --- | --- |
| `!help` | Existing permission-filtered list includes the new command for admins. |
| `!give @me Wood 1000` | Original item grant |
| `!pal.spawn @me SheepBall 50` | Original wild Lamball |
| `!xp @me 1000` | Original proximity-checked XP request |
| `!pal.give @me SheepBall 50` | Request one owned level 50 Lamball, then verify a new party or personal Palbox entry. |

Use `!pal.give SheepBall 50` for yourself, `!pal.give @Alex NegativeKoala 5` for a unique online name or `!pal.give target=PLAYERUID SheepBall 50` with a verified 32-hex ID. Use the exact species ID from [Palladium's pinned manifest](https://github.com/argseby/Palladium/blob/2cdd24f8f0cfdd20f69f7cab873bb2f0e873d892/mods/Palladium/Scripts/generated/capabilities.lua). Named encounters and special variants such as bosses and quest NPCs are excluded. Inputs accept 1–100, matching the manifest. The server may enforce a lower cap.

The [module](../../config/pal-give.lua) uses the [SDK-declared server request](https://github.com/skript023/Palworld-SDK/blob/16063fcf300da6cfc1e52c7555819382915229e9/SDK/Pal_functions.cpp) `APalPlayerState::RequestSpawnMonsterForPlayer(CharacterID, 1, Level)`. The signature does not establish whether the shipping server honors it. The command requires a free unlocked personal Palbox slot even if the party has room. It takes a party and box snapshot, requests once and reads both again after 1.5 seconds. Only one new unique instance with matching owner, species and level and no missing prior entries can confirm success. No wild spawn, manual capture, slot writes or automatic retry. Avoid other captures, trades and party changes during the check. A concurrent matching acquisition can confuse attribution. Late delivery, unsupported reflection or a disconnect can leave the outcome uncertain. **Inspect both inventories before any repeat.**

The original dispatcher, `main.lua`, permission resolver, AdminCommands and Bunyx XP stay intact. The failed `cf71046` trial stopped before bridge readiness in an offline reproduction of GH1's extra `dofile` return value. This module loads via the stock module list, uses the already required capabilities table and never calls `dofile`. The [archived PalTools branch](https://github.com/BUNYXcc/BUNYX-Docker/tree/archive/paltools-gh1) retains the [diagnosis and fix](https://github.com/BUNYXcc/BUNYX-Docker/blob/86cad5fb0f2fc75402a4b0d34e726997f8b57aa3/services/gaming/palworld/paltools/bootstrap/README.md). No dashboard, mailbox, API setup or additional network is required.

## Prepare without downtime

Run only during an approved test, in Bash on Debian from the updated `services/gaming/palworld`. Use the existing Docker context with permission to read the private lab and preserve ownership. This procedure expects the failed PalTools trial named `palworld-trial`, the working fallback stopped as `palworld-palladium-hold` and the original `palworld` stopped. Check names locally first. If they differ, identify the actual containers and their volumes before proceeding. Do not use the generic fresh-install or original-container rollback instructions here.

```bash
set -euo pipefail
umask 077
docker ps -a --filter name=palworld --format '{{.Names}} {{.Status}}'
hold=palworld-palladium-hold
test "$(docker inspect -f '{{.State.Status}}' palworld)" = exited
test "$(docker inspect -f '{{.State.Status}}' "$hold")" = exited
test "$(docker inspect -f '{{.HostConfig.AutoRemove}}' palworld-trial)" = false
! docker container inspect palworld-paltools-evidence >/dev/null 2>&1 || exit 1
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
docker build --target palladium-give -t bunyx-palladium-give:local config
docker run --rm -i --network none --user steam --entrypoint python3 bunyx-palladium-give:local - < config/check-loader.py
```

Confirm the private environment still matches the trial passwords, Debian IDs and gameplay settings. Never paste it into logs. Ensure free space for a save archive, build layers and logs. No game installation copy is made. Ensure the old dashboard is offline and restrict gameplay to testers. If the failed trial is running, issue `/Save`, verify completion and disconnect before stopping it.

## Reuse the isolated volume

```bash
test "$(docker inspect -f '{{.Id}} {{.Image}}' palworld-trial)" = "$(cat "$run/failed.id")"
if test "$(docker inspect -f '{{.State.Running}}' palworld-trial)" = true; then
  docker stop -t 120 palworld-trial
fi
test "$(docker inspect -f '{{.State.Status}}' palworld-trial)" = exited
docker rename palworld-trial palworld-paltools-evidence
docker logs --tail 5000 palworld-paltools-evidence > "$run/failed.log" 2>&1
tar -C "$server" -czf "$run/before-give.tar.gz" Pal/Saved
tar -C "$server" -dzf "$run/before-give.tar.gz" Pal/Saved
export COMPOSE_PROJECT_NAME=$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' palworld-paltools-evidence)
test -n "$COMPOSE_PROJECT_NAME"
unset COMPOSE_REMOVE_ORPHANS
bash trial.sh palladium-give "$lab"
test "$(volume_of palworld-trial)" = "$(basename "$lab")"
test "$(route_of palworld-trial)" = "$(cat "$run/route")"
test "$(docker inspect -f '{{.Image}}' palworld-trial)" = "$(docker image inspect -f '{{.Id}}' bunyx-palladium-give:local)"
docker inspect -f '{{.HostConfig.Memory}} {{.HostConfig.MemoryReservation}} {{.HostConfig.MemorySwap}} {{.HostConfig.NanoCpus}}' palworld-trial
docker port palworld-trial
docker stats --no-stream palworld-trial
```

Expect `8589934592 4294967296 8589934592 3000000000` and the same private UDP mappings. No other container may run against this test volume. The stopped evidence container retains its filesystem and refers to the reused world. The archive preserves its pre-test save. Never run Compose cleanup or orphan removal. Keep the original and fallback volumes separate.

## Xbox acceptance

After initialization, check the private markers. The module log indicates file execution. The command list and actual effects establish registration and delivery.

```bash
docker exec -u steam palworld-trial bash -ec '
  cat ue4ss/Mods/Palladium/mods.list
  grep module.loaded palladium-private/logs/palgift.log
  grep -q bridge.ready palladium-private/logs/bridge-events.jsonl
  grep -q EnterChat_Receive palladium-private/logs/bridge-events.jsonl
'
```

- [ ] Expect AdminCommands, Bunyx and PalGift. Test `!help` and the original three grants from an allowlisted ID. Wait at least two seconds between commands. Check actual effects and keep bystanders away from XP.
- [ ] An ordinary Xbox player cannot grant to themselves or anyone else. Confirm no changes for bad IDs, missing or ambiguous recipients, locked/full storage and invalid levels.
- [ ] Record party and box before the self grant. Require the verified reply, exactly one owned level 50 Lamball and no wild duplicate. Repeat for a second online recipient. Verify both inventories, summon, recall, save, reconnect and restart the trial. Check the same Pal persists once.
- [ ] Check responsiveness, memory and UDP queues. Stop on a hang, unexpected delivery or uncertain result. Require recorded live Xbox success before any additional command.

## Return to the known-good Palladium container

Use this after the evidence container has been renamed, including if launch failed. In a fresh shell set `run` to the printed recovery path. Keep diagnostic files private. This restores the preserved fallback's own world without transferring any trial changes.

```bash
set -euo pipefail
umask 077
cd "${run:?Set the printed recovery path}"
lab=$(dirname "$run")
test "$(docker inspect -f '{{.State.Status}}' palworld)" = exited
test "$(docker inspect -f '{{.Id}} {{.Image}}' palworld-palladium-hold)" = "$(cat fallback.id)"
test "$(docker inspect -f '{{.Id}} {{.Image}}' palworld-paltools-evidence)" = "$(cat failed.id)"
test "$(docker inspect -f '{{.State.Status}}' palworld-paltools-evidence)" = exited
if docker container inspect palworld-trial >/dev/null 2>&1; then
  test "$(docker inspect -f '{{.Image}}' palworld-trial)" = "$(docker image inspect -f '{{.Id}}' bunyx-palladium-give:local)"
  test "$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/palworld"}}{{.Name}}{{end}}{{end}}' palworld-trial)" = "$(basename "$lab")"
  docker stop -t 120 palworld-trial
  docker logs --tail 5000 palworld-trial > "$run/give.log" 2>&1
  docker rename palworld-trial "palworld-give-$(basename "$run")"
fi
docker rename palworld-palladium-hold palworld-trial
docker start palworld-trial
test "$(docker inspect -f '{{.Id}} {{.Image}}' palworld-trial)" = "$(cat fallback.id)"
docker port palworld-trial
docker stats --no-stream palworld-trial
```

Confirm the fallback world, original four commands, backups and Xbox reconnection. Keep the old trial and evidence stopped. The original `palworld` stays stopped.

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
