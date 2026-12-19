# Backups, releases and optional mods

**Existing BUNYX-01 deployment** — use the [PalTools copy and rollback procedure](../paltools/README.md#production-baseline-and-trial-deployment) for this PR. Keep the working Palladium image, original project, private overrides and snapshots. Do not run an update to test these modules.

Run commands from the Palworld module on the host. Announce downtime and run `/Save` before a planned stop. The setup assumes the same Docker context and project that created the container. For a master project set `PALWORLD_COMPOSE_FILE` to the absolute master file for the script and use that file for the Compose commands too. Export the original `COMPOSE_PROJECT_NAME` if you used a custom project.

## Protect the world

The image schedules an authenticated save and archive every six hours in UTC, with cleanup after seven days. Trigger a live backup and verify that a new `server/backups/palworld-save-*.tar.gz` contains `Saved/SaveGames/`. Check actual files even when the logs report success.

```bash
docker compose -f app.yaml exec -T palworld backup
```

Live archives contain `Pal/Saved` excluding nested backup directories. They share storage with the server, can race writes and omit the separate mod ban file. Copy verified archives to encrypted, access-controlled off-host storage. Keep historical copies of `.env` separately in a secret store.

For an offline snapshot create a private directory outside the game tree on a share with room for the entire installation. Adapt this example to your storage.

```bash
mkdir -p -m 700 /mnt/user/private-backups/palworld
bash maintenance.sh backup /mnt/user/private-backups/palworld
```

The script looks up the existing container's actual named volume, checks for installation and saves, stops the service, archives the server tree except rolling archives and reads the save directory back from the tarball. Keep only archives reported verified. A failure can leave a partial file. Keep the service stopped until inspected. For a backup alone restart with `docker compose -f app.yaml start palworld`.

## Update deliberately

Automatic game updates are disabled. First boot or a missing Steam manifest or launcher can still trigger installation. Investigate missing files before restarting an existing world. Freeze config and storage changes during maintenance. Record the game build from `server/steamapps/appmanifest_2394010.acf`, the image ID from `docker inspect -f '{{.Image}}' palworld`, the mode and the Git revision. Retain the old image by tagging it locally before rebuilding.

For a game update run this **instead of** the backup-only command. It performs the same offline backup first and aborts before the updater on failure.

```bash
bash maintenance.sh update /mnt/user/private-backups/palworld
```

This runs a disposable setup-only container with boot updates enabled and no published ports. Check Steam logs and manifest build ID explicitly. A failed update lookup can leave the old version in place. For an image or mod update, take the offline backup before changing pins, review the new source, hashes and launch line, and rebuild. Do not let an external auto-updater replace this container.

Keep `PALWORLD_MODE=vanilla` in the live environment. Start vanilla with access restricted and test a save/rejoin before reopening.

```bash
docker compose -f app.yaml up -d --build --force-recreate palworld
```

## Restore and rollback

1. Stop Palworld. Preserve the failed tree and current secrets separately. Keep the same server stopped throughout restoration and ensure no other instance writes to the volume.
2. Test `tar -tzf` on the trusted archive and extract to an empty staging directory. A full snapshot contains `PalServer.sh`, `steamapps/`, `Pal/Saved/` and any `admin-bans.json`. For the default path, with the verified absolute archive path assigned to `ARCHIVE`, use the following commands while stopped.

```bash
base=/mnt/user/appdata/palworld
stage=$(mktemp -d "$base/restore-XXXXXXXX") &&
  tar -xzf "$ARCHIVE" -C "$stage" &&
  test -f "$stage/PalServer.sh" &&
  test -d "$stage/Pal/Saved/SaveGames" &&
  mv "$base/server" "$stage.previous" &&
  mv "$stage" "$base/server"
```

3. For a rolling archive **instead**, extract into a fresh directory, move the current `server/Pal/Saved` aside and move the extracted `Saved` into `server/Pal/`. Keep the matching server binaries and mod bans. Never merge world and player files from different points in time.
4. Restore corresponding settings and image pins, check ownership, then force recreate. The image rewrites the INI. Verify world ID, player progress, guilds and saves on restricted access. Retain the previous tree until verified. A restored older server may reject newer clients. Downgrading the image alone does not revert a Steam installation or save migration.

## Native Linux mod trial

Use the [isolated trial and rollback procedure](../troubleshooting/README.md). The normal service uses the Linux image. Keep the verified offline archive, private environment file and original container available until sign-off. Changes made on trial copies do not transfer back.

## Future Pterodactyl migration

The [native Palworld egg](https://github.com/pterodactyl/game-eggs/blob/main/palworld/egg-palworld.json) uses a SteamCMD Debian image, a settings parser and an RCON console loop. Evaluate it on a separate Wings allocation. Audit the parser, startup updates, crossplay and ranch keys, and replace or isolate that RCON dependency before use. Allocate only game and query UDP publicly. Translate the quota to 300% CPU, 8192 MiB memory and zero swap, and check whether Wings can preserve the soft reservation. Test the panel backup schedule and pre-update stop separately. Import a stopped copy of `Pal/Saved` under the egg's install root, adjust ownership, and test the full founder checklist. A custom egg/image would need its own verified native loader integration. Keep the Compose installation stopped during cutover and retain it for rollback. No Panel or Wings dependency is installed here.
