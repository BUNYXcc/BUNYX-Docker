# BUNYX PalTools

**Use Palladium 4.27.6 with GH1 for the existing server. Keep PalTools on an isolated copy.** The owner reported native Linux v1.1.0.106683 (Steam build 27199143), unmodified Xbox play via the NetBird UDP Reverse Proxy, player-ID authorization, help, item grants, wild spawning and XP working on BUNYX-01. The [dkoz trial](../admin/README.md#dkoz-udp-stall) stopped processing UDP. Palladium is our recommendation for this build.

| Path | Evidence | Boundary |
| --- | --- | --- |
| [Existing Palladium](../palladium/README.md) | Owner-confirmed game session and effects | Keep its existing container, image, configuration and world. Xbox gameplay does not certify every console input method. |
| PalTools chat | **Live failure at `cf71046`** despite working Xbox gameplay. [Startup regression and diagnostics](bootstrap/README.md). | Corrected bootstrap passed offline. Require a new isolated Xbox test of help, items, wild spawn and XP. |
| [Offline dashboard](web/index.html) | Local HTML, JS, CSS and [versioned references](catalog/README.md) | Search and copy without a server. No live state or execution in file mode. |
| [Private dashboard services](deploy/README.md) | Separate optional dashboard and [API](api/README.md), for trial only | Require owner-only NetBird policy and existing private Traefik HTTPS. Authentik is optional. No live sign-in, NetBird policy or Xbox session has been tested in the cloud. |
| Unavailable features | [Pal](pals.md), [player](player.md) and [base](base.md) investigations | Keep dashboard mutations disabled for unverified Pal attributes. Do not assume that every database entry is safe in game. |

## Play and administer

Use a single trusted 32-hex `PlayerUId` in `PALWORLD_PALLADIUM_ADMINS`. See [identification](../palladium/README.md#authorize-only-trusted-players). PalTools rejects a list, zero, malformed or missing IDs. Original Palladium still supports its existing list. The dashboard maps approved NetBird owner devices to that ID. Optional Authentik adds an owner UID check. There is no administrator password in a generated command.

Omit the recipient for yourself. Put `@me`, a unique online `@Name` (one word), or `@` followed by a full online PlayerUId first. Use the ID for spaces or duplicate names. Display names never authorize actions. Online presence can lag by two scans. Confirm changes on the intended character. All implemented commands are available to the owner by default. To disable individual commands on the trial, set e.g. `PALTOOLS_DISABLED=pal.give,pal.edit,time` before creation. Use canonical keys without `!`. Aliases and dashboard calls use the same checks.

| Action | Example | What to verify |
| --- | --- | --- |
| Original commands | `!give @me Wood 1000` · `!pal.spawn @me SheepBall 50` · `!xp @me 1000` · `!help` | Retest the confirmed syntax through the new dispatcher. |
| Items | `!g Wood 1000` · `!g @Alex Gold Coin 10` · `!count Wood` | Palladium accepts 1–9999 per operation. Compare the count before and after. |
| Wild Pal | `!ps Lamball 50` | The NPC appears near the target. No ownership transfer. |
| [Owned Pals](pals.md) | `!pg SheepBall 5` · `!pal.list` · `!pal.inspect ABCDEF123456` | Verify capture before editing. Use personal instance IDs. The grant may leave a wild actor. |
| XP | `!xp 1000` | One-metre radius, cancels near bystanders within two metres. Check party XP. Use positive signed 32-bit amounts exactly representable by the SDK float. Split large amounts that lose precision. |
| [Player and technology](player.md) | `!heal` · `!god on` · `!tp @Alex` · `!tech.points 1` · `!tech.ancient 1` · `!time 14` | Manuals require consumption. Recipe unlock is a separate request that can spend points. |
| [Base observation](base.md) | `!base.status` · `!base.workers 2` | Requires manual game-data snapshot. Observations span the world. |
| Find IDs | `!si wood` · `!sp lamball` · `!ss artisan` · `!search active roly` | Use `!search item sphere #2` for more results. Exact IDs resolve first, then unique names. `Lamball` selects SheepBall over the quest actor. |
| Help | `!help items` · `!help pal 2` · `!help player` · `!help tech` · `!help base` · `!help pal.edit` | Three commands per category page. `!help source` provides source information even to guests. |

The owner can intentionally repeat a grant. Guest throttling stays in Palladium. Allow a pending capture to finish before another operation on the same player. Overlapping inventory read-backs can produce an uncertain quantity. A grant may be partial or dropped. The manifest has a count operation and no reliable preflight for free stack capacity across inventory types. Do not infer space from static stack metadata. Full inventory enumeration, removal and quantity replacement remain unavailable.

## Production baseline and trial deployment

**If the failed PalTools trial is still present, stop here.** [Collect its evidence](bootstrap/README.md#collect-evidence-without-restarting-the-trial) and preserve the separately held Palladium fallback. The procedure below applies only when the healthy baseline is active.

**The working Palladium server is `palworld-trial`. The original `palworld` stays stopped throughout.** Keep the existing Palladium container, writable layer, image and volume for rollback. A rename does not change Compose labels. Do not run Compose cleanup, orphan removal, pruning or service recreation against either project. Keep the existing NetBird route and Docker bridge unchanged. Restrict gameplay to testers during the maintenance window.

Run from the updated `services/gaming/palworld` on Debian in one Bash session with local Docker access, Compose 2.24.4+ and permission to preserve file ownership. For the optional dashboard, complete the [private access checks](deploy/README.md) first. Use the separate dashboard project only for its API. Keep all evidence and credentials private.

### Check the running deployment

The helper reads UDP bindings, public and query ports and the dedicated bridge from the stopped original. Check these against the **running** Palladium container before downtime. Stop on any mismatch. Expect a single user-defined bridge, private game UDP and optional private query UDP, no TCP publications, a healthy Xbox session, and 8 GiB memory and total swap-inclusive limit, 4 GiB soft reservation and three CPU equivalents. Confirm automatic removal is off so stopping the one-off will preserve it.

```bash
set -euo pipefail
umask 077
test "$(docker inspect -f '{{.State.Status}}' palworld)" = exited
test "$(docker inspect -f '{{.State.Status}} {{.HostConfig.AutoRemove}}' palworld-trial)" = 'running false'
! docker container inspect palworld-palladium-hold >/dev/null 2>&1 || exit 1
route() {
  docker inspect -f '{{json .HostConfig.PortBindings}} {{range $n, $_ := .NetworkSettings.Networks}}{{$n}} {{end}}{{println}}{{range .Config.Env}}{{if or (eq (index (split . "=") 0) "PUBLIC_PORT") (eq (index (split . "=") 0) "QUERY_PORT")}}{{println .}}{{end}}{{end}}' "$1" | LC_ALL=C sort
}
limits='{{.HostConfig.Memory}} {{.HostConfig.MemoryReservation}} {{.HostConfig.MemorySwap}} {{.HostConfig.NanoCpus}}'
docker port palworld-trial
route palworld-trial
test "$(route palworld)" = "$(route palworld-trial)"
test "$(docker inspect -f "$limits" palworld-trial)" = '8589934592 4294967296 8589934592 3000000000'
volume=$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/palworld"}}{{.Name}}{{end}}{{end}}' palworld-trial)
live=$(docker volume inspect -f '{{.Options.device}}' "$volume")
test -d "$live/Pal/Saved/SaveGames"
grep -E '"buildid"[[:space:]]+"27199143"' "$live/steamapps/appmanifest_2394010.acf"
source_dir=$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' palworld-trial)
test -s "$source_dir/.env"
free -h
du -sh "$live"
df -h "$live" "$(docker info -f '{{.DockerRootDir}}')"
```

The inspected 9.8 GiB available memory and 32 GiB free disk are snapshots. Recheck before building and again before copying. Avoid simultaneous game servers. Require free space for two complete copies plus logs and backup growth, and sufficient Docker build space. Confirm the working directory still holds the exact protected Palladium environment. Compare it privately with deployed settings including any overrides and owner ID. If the directory changed, use the verified deployment copy instead. Never print or commit the environment. Keep the verified pre-modification backup off-host.

### Preserve the fallback and prepare the copy

Record the recovery path before stopping anything. Use a fresh project and separate recovery image tag because the helper builds into the shared local trial tag. Check the new project and volume names are unused. Preflight while Palladium remains available.

```bash
lab=$(mktemp -d "$(dirname "$live")/palworld-test-XXXXXXXX")
printf 'Retain private recovery directory %s\n' "$lab"
project="paltools-$(basename "$lab" | tr '[:upper:]' '[:lower:]')"
test -z "$(docker ps -aq --filter "label=com.docker.compose.project=$project")"
! docker volume inspect "$(basename "$lab")" >/dev/null 2>&1 || exit 1
docker inspect -f '{{.Id}} {{.Image}}' palworld-trial > "$lab/identity"
docker inspect -f '{{json .HostConfig.PortBindings}} {{.HostConfig.NetworkMode}}' palworld-trial > "$lab/route"
docker image tag "$(docker inspect -f '{{.Image}}' palworld-trial)" "bunyx-palladium-hold:$project"
cp "$source_dir/.env" "$lab/original.env"
mkdir "$lab/module"
cp -a app.yaml trial.sh config overrides paltools "$lab/module/"
cp "$lab/original.env" "$lab/module/.env"
chmod 600 "$lab/module/.env"
docker build --target paltools -t "bunyx-paltools-preflight:$project" config
docker run --rm -i --network none --user steam --entrypoint python3 "bunyx-paltools-preflight:$project" - < config/check-loader.py
```

Edit only `"$lab/module/.env"` for one verified owner ID and optional disabled commands. Announce downtime, run `/Save` and confirm it finished. Stop and rename the healthy container. The following archive includes the world and configuration from its actual mount, excluding rolling backups. Keep an encrypted off-host copy. If any step fails after stopping, use rollback below immediately.

```bash
test "$(docker inspect -f '{{.Id}} {{.Image}}' palworld-trial)" = "$(cat "$lab/identity")"
docker stop -t 120 palworld-trial
docker rename palworld-trial palworld-palladium-hold
test "$(docker inspect -f '{{.State.Status}}' palworld-palladium-hold)" = exited
tar -C "$live" --exclude='./backups' -czf "$lab/baseline.tar.gz" .
tar -tzf "$lab/baseline.tar.gz" ./Pal/Saved/SaveGames/ >/dev/null
mkdir "$lab/server"
tar -xzf "$lab/baseline.tar.gz" -C "$lab/server"
diff -qr "$live/Pal/Saved" "$lab/server/Pal/Saved"
export COMPOSE_PROJECT_NAME="$project"
unset COMPOSE_REMOVE_ORPHANS
cd "$lab/module"
```

### Launch once

For [base observation](base.md), optionally export `PALWORLD_TRIAL_GAMEDATA=true` before launch. **Dashboard users** follow the [dashboard launch guide](deploy/README.md#start-after-approval-on-the-trial-copy) from this point and use `bash trial.sh paltools "$lab" dashboard` instead of the chat-only command. Do not launch both. Keep this shell's unique project name for the game.

```bash
bash trial.sh paltools "$lab"
```

For either launch, confirm the trial uses only the copied world, the same UDP route and resource limits, and restart disabled. Stop on any difference. Never set `PALTOOLS_TRIAL` on the fallback.

```bash
test "$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/palworld"}}{{.Name}}{{end}}{{end}}' palworld-trial)" = "$(basename "$lab")"
test "$(route palworld-trial)" = "$(route palworld)"
test "$(docker inspect -f "$limits" palworld-trial)" = '8589934592 4294967296 8589934592 3000000000'
test "$(docker inspect -f '{{.HostConfig.RestartPolicy.Name}}' palworld-trial)" = no
docker port palworld-trial
docker stats --no-stream palworld-trial
```

## Rollback to the working deployment

Use this after a trial or interrupted preparation. If responsive, undo god mode and verify defense. If the dashboard was started or partially created, follow its [shutdown procedure](deploy/README.md#stop-and-roll-back) first with the original private directory. Use a fresh Bash session if necessary and set `lab` to the printed absolute path. Run only after verifying that this is the intended recovery directory. Any unexpected identity or name collision requires manual inspection. Never remove the saved Palladium container.

```bash
set -euo pipefail
umask 077
test -s "$lab/identity"
test "$(docker inspect -f '{{.State.Status}}' palworld)" = exited
identity=$(cat "$lab/identity")
project="paltools-$(basename "$lab" | tr '[:upper:]' '[:lower:]')"
if docker container inspect palworld-palladium-hold >/dev/null 2>&1; then
  test "$(docker inspect -f '{{.Id}} {{.Image}}' palworld-palladium-hold)" = "$identity"
  if docker container inspect palworld-trial >/dev/null 2>&1; then
    test "$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' palworld-trial)" = "$project"
    test "$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/palworld"}}{{.Name}}{{end}}{{end}}' palworld-trial)" = "$(basename "$lab")"
    if test "$(docker inspect -f '{{.State.Running}}' palworld-trial)" = true; then
      docker stop -t 120 palworld-trial
    fi
    docker logs --tail 5000 palworld-trial > "$lab/trial.log" 2>&1 || echo 'No trial log'
    wd=$(docker inspect -f '{{.Config.WorkingDir}}' palworld-trial)
    docker cp "palworld-trial:$wd/palladium-private/logs/paltools-startup.log" "$lab/startup.log" || echo 'No startup log'
    docker cp "palworld-trial:$wd/palladium-private/logs/paltools.log" "$lab/audit.log" || echo 'No trial audit file'
    docker rm palworld-trial
  fi
  docker rename palworld-palladium-hold palworld-trial
fi
test "$(docker inspect -f '{{.Id}} {{.Image}}' palworld-trial)" = "$identity"
test "$(docker inspect -f '{{json .HostConfig.PortBindings}} {{.HostConfig.NetworkMode}}' palworld-trial)" = "$(cat "$lab/route")"
if test "$(docker inspect -f '{{.State.Running}}' palworld-trial)" = false; then
  docker start palworld-trial
fi
docker port palworld-trial
docker stats --no-stream palworld-trial
```

This also handles a failure between stopping and renaming Palladium, or before the trial container exists. Verify the original world, owner permissions, backups, Xbox reconnect and all three grants. Leave `palworld` stopped. Never merge trial saves, rewards, settings or mailbox files into the healthy server. Keep the private evidence and recovery image until sign-off. Use the [restore procedure](../operations/README.md#restore-and-rollback) only for damage to the preserved world.

## Founder acceptance checklist

- [ ] Use [loader and UDP diagnostics](../troubleshooting/README.md#diagnose-each-stage). Verify GH1 indices, event loop, Palladium 4.27.6 and only PalTools in its module list. Watch [receive queues](../admin/README.md#dkoz-udp-stall) at startup, idle, first join and during commands.
- [ ] Join with unmodified Xbox, test a guest and the owner separately. Verify guest denial against actual game state, including raw Palladium actions. Test a disabled command, same-name players, invalid numbers, full storage and disconnects. Test command entry on Xbox separately from a PC owner targeting Xbox.
- [ ] Record quantities before and after two identical intentional grants. Complete [capture and edit checks](pals.md) before [technology](player.md) and [industrial](base.md) checks. Verify a full save, reconnect, recall, storage and `docker restart -t 120 palworld-trial`. Compare both inventories and unrelated players.
- [ ] Test the [private dashboard boundary](deploy/README.md) from outside NetBird, a denied peer, a LAN-only client and the owner. Test wrong-identity denial if Authentik is enabled. Replay the same request ID and expect one operation. Two intentional clicks with separate IDs must remain distinct. Stop the dashboard and retest chat.
- [ ] Compare idle and loaded CPU, memory and UDP queue with Palladium. Exercise four players, a busy base and at least one six-hour backup cycle, then a 24-hour soak. Check for sustained growth, stalled packets, errors, missed backups or OOM via `docker inspect -f '{{.State.OOMKilled}}' palworld-trial`. Abort on regression, capture private evidence and roll back. Do not raise the memory ceiling to hide a leak.
- [ ] Repeat rollback and verify the preserved Palladium identity and world. Keep the original stopped. Record the build, timestamps, client platform and observed effects for each command before changing its compatibility label.

See [architecture, source and extraction plan](architecture.md).

## Sources and licensing

- The [pinned Palladium tree](https://github.com/argseby/Palladium/tree/2cdd24f8f0cfdd20f69f7cab873bb2f0e873d892) supplies the module host, capability manifest, grant paths and ID tables. The [installer](../config/paltools/install.sh) records our trial-only modifications to the released Lua scripts. BUNYX PalTools additions are distributed under [AGPL v3](catalog/license/README.md) with the [metadata exceptions and notices](catalog/README.md). The surrounding Compose repository retains its own license.
- Provide every network user access to the exact corresponding source, including upstream revisions, build scripts and modifications. The trial advertises `!help source`. If the branch is private, changes or disappears, supply an accessible matching archive and update that offer before use. Do not include credentials, saves or private logs.
- [SDK class declarations](https://github.com/skript023/Palworld-SDK/blob/16063fcf300da6cfc1e52c7555819382915229e9/SDK/Pal_classes.hpp), [structs and enums](https://github.com/skript023/Palworld-SDK/blob/16063fcf300da6cfc1e52c7555819382915229e9/SDK/Pal_structs.hpp), [dkoz capture precedent](https://github.com/dkoz/AdminCommands/blob/22ffb3916caa696f5246079bffdd4316b4ec5661/AdminCommands/Scripts/modules/spawn.lua) and [Pocketpair game data](https://docs.palworldgame.com/api/rest-api/game-data) informed the trial. These references cannot establish runtime compatibility with this Linux build.
