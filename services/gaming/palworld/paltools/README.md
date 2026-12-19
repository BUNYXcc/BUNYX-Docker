# BUNYX PalTools

**Use Palladium 4.27.6 with GH1 for the existing server. Keep PalTools on an isolated copy.** The owner reported native Linux v1.1.0.106683 (Steam build 27199143), unmodified Xbox play via the NetBird UDP Reverse Proxy, player-ID authorization, help, item grants, wild spawning and XP working on BUNYX-01. The [dkoz trial](../admin/README.md#dkoz-udp-stall) stopped processing UDP. Palladium is our recommendation for this build.

| Path | Evidence | Boundary |
| --- | --- | --- |
| [Existing Palladium](../palladium/README.md) | Owner-confirmed game session and effects | Keep its existing container, image, configuration and world. Xbox gameplay does not certify every console input method. |
| PalTools chat | New trial image, pinned framework plus offline engine doubles | Verify all commands again on the copied world, including the three grants. |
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

**Production stays on its existing Palladium container.** No database migration or production Compose recreation is required for this PR. Retain the original project files and any host-specific networking overrides. The generic `app.yaml` alone does not encode the site's private host IPs or subnet. Never use it alone to recreate this site. Keep automatic backups active. Keep the verified pre-modification archive off-host.

On BUNYX-01 (Debian), from `services/gaming/palworld` in the updated checkout, use one Bash session. This procedure assumes the existing `palworld` container uses a named bind-backed volume and the same private `.env`. Confirm actual deployed settings match, including any overrides to passwords and world settings. Stop if they differ. Require Compose 2.24.4+, private SSD storage with room for two full copies and restricted tester access. Preflight while production is still available.

```bash
set -euo pipefail
umask 077
test "$(docker inspect -f '{{.State.Status}}' palworld)" = running
docker port palworld
docker inspect -f '{{.HostConfig.Memory}} {{.HostConfig.MemoryReservation}} {{.HostConfig.MemorySwap}} {{.HostConfig.NanoCpus}}' palworld
docker build --target paltools -t bunyx-palworld-trial:local config
docker run --rm -i --network none --user steam --entrypoint python3 bunyx-palworld-trial:local - < config/check-loader.py
volume=$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/palworld"}}{{.Name}}{{end}}{{end}}' palworld)
live=$(docker volume inspect -f '{{.Options.device}}' "$volume")
test -d "$live/Pal/Saved/SaveGames"
grep -E '"buildid"[[:space:]]+"27199143"' "$live/steamapps/appmanifest_2394010.acf"
lab=$(mktemp -d "$(dirname "$live")/palworld-test-XXXXXXXX")
printf 'Retain private recovery directory %s\n' "$lab"
docker inspect -f '{{.Id}} {{.Image}}' palworld > "$lab/identity"
docker inspect -f '{{json .HostConfig.PortBindings}} {{.HostConfig.NetworkMode}}' palworld > "$lab/route"
cp -p .env "$lab/original.env"
mkdir "$lab/module"
cp -a app.yaml trial.sh config overrides paltools "$lab/module/"
cp .env "$lab/module/.env"
chmod 600 "$lab/module/.env"
```

Check `8589934592 4294967296 8589934592 3000000000`, the private IP-bound game UDP port and optional query UDP binding. Leave the original NetBird route and dedicated Docker bridge untouched. Edit only `"$lab/module/.env"` to set the existing owner ID and optional disabled commands. No user credentials go into Git. Announce maintenance, use `/Save` in game, then run the following. The archive excludes rolling backups. The trial uses a separate copy.

```bash
docker stop -t 120 palworld
test "$(docker inspect -f '{{.State.Status}}' palworld)" = exited
tar -C "$live" --exclude='./backups' -czf "$lab/baseline.tar.gz" .
tar -tzf "$lab/baseline.tar.gz" ./Pal/Saved/SaveGames/ >/dev/null
mkdir "$lab/server"
tar -xzf "$lab/baseline.tar.gz" -C "$lab/server"
cd "$lab/module"
bash trial.sh paltools "$lab"
docker port palworld-trial
docker inspect -f '{{.HostConfig.Memory}} {{.HostConfig.MemoryReservation}} {{.HostConfig.MemorySwap}} {{.HostConfig.NanoCpus}}' palworld-trial
docker stats --no-stream palworld-trial
```

For [base observation](base.md) use `PALWORLD_TRIAL_GAMEDATA=true` before the trial invocation. For the [optional private dashboard](deploy/README.md) follow its prerequisites first and append `dashboard` to that invocation. Launch **once**. Never reuse the same save for parallel containers. The helper reuses the original bridge and explicit UDP binds. It refuses wildcard/public bindings for PalTools. The one-off container has restart disabled. Never set `PALTOOLS_TRIAL` in production or run `compose up` with this build target. The guard runs before upstream initialization.

## Rollback to the working deployment

If god mode was enabled, undo it and verify defense if responsive. If using the dashboard, run `bash paltools/deploy/dashboard.sh down "$lab" "$private"` first, using the exact private directory from its setup. Save trial diagnostics privately. In a new shell set `lab` to the printed absolute directory before running this block. If a trial failed before launch, no removal is needed.

```bash
set -euo pipefail
umask 077
test -f "$lab/identity"
if docker container inspect palworld-trial >/dev/null 2>&1; then
  test "$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/palworld"}}{{.Name}}{{end}}{{end}}' palworld-trial)" = "$(basename "$lab")"
  docker stop -t 120 palworld-trial
  docker logs --tail 5000 palworld-trial > "$lab/trial.log" 2>&1
  wd=$(docker inspect -f '{{.Config.WorkingDir}}' palworld-trial)
  docker cp "palworld-trial:$wd/palladium-private/logs/paltools.log" "$lab/audit.log" || echo 'No trial audit file'
  docker rm palworld-trial
fi
test "$(docker inspect -f '{{.Id}} {{.Image}}' palworld)" = "$(cat "$lab/identity")"
test "$(docker inspect -f '{{json .HostConfig.PortBindings}} {{.HostConfig.NetworkMode}}' palworld)" = "$(cat "$lab/route")"
docker start palworld
docker port palworld
docker stats --no-stream palworld
```

Verify the original world, owner authorization, backups, Xbox reconnect and the original three grants. Do not transfer trial rewards or settings. Keep `$lab` private until evidence is archived. Use the [restore procedure](../operations/README.md#restore-and-rollback) only for damage to the original. Deployment of experimental handlers against production remains deferred until acceptance and separate authorization.

## Founder acceptance checklist

- [ ] Use [loader and UDP diagnostics](../troubleshooting/README.md#diagnose-each-stage). Verify GH1 indices, event loop, Palladium 4.27.6 and only PalTools in its module list. Watch [receive queues](../admin/README.md#dkoz-udp-stall) at startup, idle, first join and during commands.
- [ ] Join with unmodified Xbox, test a guest and the owner separately. Verify guest denial against actual game state, including raw Palladium actions. Test a disabled command, same-name players, invalid numbers, full storage and disconnects. Test command entry on Xbox separately from a PC owner targeting Xbox.
- [ ] Record quantities before and after two identical intentional grants. Complete [capture and edit checks](pals.md) before [technology](player.md) and [industrial](base.md) checks. Verify a full save, reconnect, recall, storage and `docker restart -t 120 palworld-trial`. Compare both inventories and unrelated players.
- [ ] Test the [private dashboard boundary](deploy/README.md) from outside NetBird, a denied peer, a LAN-only client and the owner. Test wrong-identity denial if Authentik is enabled. Replay the same request ID and expect one operation. Two intentional clicks with separate IDs must remain distinct. Stop the dashboard and retest chat.
- [ ] Compare idle and loaded CPU, memory and UDP queue with Palladium. Exercise four players, a busy base and at least one six-hour backup cycle, then a 24-hour soak. Check for sustained growth, stalled packets, errors, missed backups or OOM via `docker inspect -f '{{.State.OOMKilled}}' palworld-trial`. Abort on regression, capture private evidence and roll back. Do not raise the memory ceiling to hide a leak.
- [ ] Repeat rollback and verify the original container identity and world. Record the build, timestamps, client platform and observed effects for each command before changing its compatibility label.

See [architecture, source and extraction plan](architecture.md).

## Sources and licensing

- The [pinned Palladium tree](https://github.com/argseby/Palladium/tree/2cdd24f8f0cfdd20f69f7cab873bb2f0e873d892) supplies the module host, capability manifest, grant paths and ID tables. The [installer](../config/paltools/install.sh) records our trial-only modifications to the released Lua scripts. BUNYX PalTools additions are distributed under [AGPL v3](catalog/license/README.md) with the [metadata exceptions and notices](catalog/README.md). The surrounding Compose repository retains its own license.
- Provide every network user access to the exact corresponding source, including upstream revisions, build scripts and modifications. The trial advertises `!help source`. If the branch is private, changes or disappears, supply an accessible matching archive and update that offer before use. Do not include credentials, saves or private logs.
- [SDK class declarations](https://github.com/skript023/Palworld-SDK/blob/16063fcf300da6cfc1e52c7555819382915229e9/SDK/Pal_classes.hpp), [structs and enums](https://github.com/skript023/Palworld-SDK/blob/16063fcf300da6cfc1e52c7555819382915229e9/SDK/Pal_structs.hpp), [dkoz capture precedent](https://github.com/dkoz/AdminCommands/blob/22ffb3916caa696f5246079bffdd4316b4ec5661/AdminCommands/Scripts/modules/spawn.lua) and [Pocketpair game data](https://docs.palworldgame.com/api/rest-api/game-data) informed the trial. These references cannot establish runtime compatibility with this Linux build.
