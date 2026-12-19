# Industrial base inspection on a trial copy

**Experimental, read-only and world-wide.** Only the owner may invoke `base.status` and `base.workers`. Either permission can reveal aggregated activity across multiple guilds. Disable both with `PALTOOLS_DISABLED=base.status,base.workers` if that scope is inappropriate. There is no player, guild or base selector.

| Chat command | What it reports |
| --- | --- |
| `!base.status` | Age in seconds, visible PalBox and base worker counts, active workers among those reporting activity and workers below maximum HP among those with usable HP data. A denominator of zero means there was no measurement. |
| `!base.workers` or `!base.workers 2` | One group per page, ordered by actor class and AI action (falling back to action). Counts refer to observed base Pals. Missing or unsafe labels become `unknown`. |

Activity alone cannot establish productivity. A worker might be moving, eating or sleeping. Compare the same production queue and storage counts on Xbox over a timed interval, keeping player count and loaded areas constant. Verify individual assignments and work suitability in the Palbox. Neither the snapshot nor Palladium's pinned species catalog supplies current skill ranks.

## Run a manual inspection

1. Follow the [PalTools trial procedure](README.md) to prepare the disposable copy and command permissions. At the trial start step use the following invocation **once**, replacing the normal trial launch. Keep the original container stopped and intact. Do not add the flag to the live environment.

   ```bash
   PALWORLD_TRIAL_GAMEDATA=true bash trial.sh paltools "$lab"
   ```

2. After startup and Xbox login, run the following command from the Docker host each time a fresh view is needed. Watch `docker stats --no-stream palworld-trial` and avoid taking snapshots near the memory ceiling.

   ```bash
   docker exec -u steam palworld-trial python3 ue4ss/Mods/PalTools/base_snapshot.py
   ```

3. Within five minutes run the chat commands above. Requests never trigger collection. A failed refresh invalidates the previous report. For a missing report check that the trial flag was set at creation, the private REST service is healthy and the schema still matches. Avoid dumping the raw response, which can contain IP addresses, player IDs, names and coordinates.
4. To disable collection, remove the trial via the standard rollback procedure. Start a new trial without the flag if needed. The report is outside the world mount and disappears with the trial container.

The importer makes one authenticated loopback request with an eight-second socket timeout. It uses the existing private REST interface, reads credentials from the container environment and follows no redirects. It rejects responses above 8 MiB or over 200 distinct worker groups. It atomically stores only counts, class/action groups and the collection start time in `palladium-private/.state/base-counts.txt` with mode `0600`. Lua reads at most 32 KiB plus one overflow byte. Expiration prevents chat access to stale counts but leaves the file until refresh or removal.

## Evidence and limits

- Pocketpair **Palworld Server Guide 1.1.0**, REST API **Get world actor snapshot** (`docs.palworldgame.com/api/rest-api/game-data`), documents `-enable-gamedata-api`, `ActorData`, `PalBox` and `Character` with `UnitType = BaseCampPal`. There is no documented stable worker-to-base key. Even two Palboxes in the same guild must remain distinguishable for targeted actions. Proximity or guild membership alone cannot establish assignment.
- `thijsvanloef/palworld-server-docker` v2.8.2 Linux, `scripts/start.sh` and `scripts/helper_functions.sh`, provide the startup flag and authenticated loopback route. No REST or RCON port should be published.
- `argseby/Palladium@2cdd24f` (4.27.6), `mods/Palladium/Scripts/generated/capabilities.lua` and `main.lua`, expose no base management action. The bounded `pal.list` has no reliable base assignment. **Unregistered** commands include `!base.heal` pending exact assignment and safe Pal restoration, `!base.repair` pending ownership and structure-specific repair support, and `!base.restock` pending verified container identity, authorization, capacity and duplicate prevention. A player item grant cannot safely stand in for a storage transaction.

## Checks

Offline simulated HTTP data and Lua 5.4 exercised worker filtering, grouped counts, redaction, invalid labels, cache permissions, paging, stale and absent reports and invalidation on HTTP 401. No live game-data, container or Xbox test of these commands has run here.

On the isolated trial, confirm guest denial and disabled-command checks. Compare a known base roster with the report, including an injured worker, a party Pal and a wild Pal. Check that a second guild adds only anonymous counts. Move one worker into storage and confirm that results change only after explicit refresh. Reject out-of-range pages and expired data. Compare CPU, memory and Xbox latency before and during import. Stop if UDP processing stalls. Save, restart and reconnect to verify unchanged assignments, storage and structures. Verify the trial leaves no new published ports or production files.
