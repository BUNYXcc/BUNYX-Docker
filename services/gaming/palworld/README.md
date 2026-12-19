# Palworld on Debian and Unraid

Host four players on a native Linux x86-64 dedicated server. The default is **listed and password protected** so Xbox players can find it. No client downloads beyond the unmodified game are required. Start with vanilla. The optional Linux mod path is experimental.

**BUNYX-01** — Prefer [Palladium 4.27.6 with GH1](palladium/README.md) over dkoz AdminCommands, which stalled UDP. The owner confirmed native Linux 1.1.0.106683 (27199143), Xbox gameplay through NetBird, PlayerUId authorization, item grants, wild spawning and XP. Keep that deployment intact. The optional [palladium-give trial](palladium/give/README.md) adds only `!pal.give`. **Xbox trial 8869e8a crashed on the owned grant. Keep it disabled.** XP also prompted for native authentication in a later test. See the trial notes before retesting. See the [loader investigation](troubleshooting/README.md) for the earlier crashes.

[BUNYX PalTools static reference](reference/README.md) provides offline item and Pal search and generates text to paste into chat. It runs independently of the server.

## Founder deployment checklist

- [ ] Confirm an SSD-backed private share, free space for the installation and a full backup, Docker Compose v2 with BuildKit, 32-bit Linux executable support for SteamCMD and outbound Steam access. Check the host can enforce CPU, memory and swap limits.
- [ ] Set unique passwords and an innocuous server name, check UID/GID, validate the model and confirm both UDP ports are free. Retain the existing NetBird proxy and UDP bindings.
- [ ] Start vanilla and confirm the Steam installation, world creation, save and restart. Check actual limits and watch memory through a busy session.
- [ ] Use the existing NetBird UDP ingress. From outside the LAN verify Xbox discovery, wrong-password rejection, successful join, simultaneous Steam join and persistence after reconnect. Verify both admin TCP ports are unreachable.
- [ ] Restore an offline backup on isolated storage. Record the image ID, game build, settings and working client versions.
- [ ] Preserve the confirmed Palladium container and private configuration. Complete the [owned Pal acceptance checklist](palladium/give/README.md#xbox-acceptance) on the existing isolated world before considering promotion.
- [ ] Confirm the intended audience before opening admission. Leave the public override off for private play.

## Prepare the module

Run these commands from `services/gaming/palworld/` on the Docker host. On BUNYX-01 use the actual Debian data directory and existing service account IDs. The example path is for new installations only. Follow the [isolated test runbook](palladium/give/README.md) for the existing installation. Only give the service its own directory. The image changes ownership recursively.

```bash
umask 077
cp -n .env.example .env
chmod 600 .env
mkdir -p /srv/palworld/server
```

Edit `.env`. Generate two different high-entropy hexadecimal values in a password manager. Set `PALWORLD_PASSWORD` for players and `PALWORLD_ADMIN_PASSWORD` for trusted admins. Use plain alphanumerics without quotes, commas, spaces or newlines. Never source this file as shell code. Keep it, generated INIs, archives and Docker access private. Docker operators can inspect environment values. Avoid debug logs and never post rendered Compose output.

`PALWORLD_DATA_PATH` is the absolute parent of `server/`. The bind-backed named volume mounts that directory at `/palworld`. Keep the path stable. Docker retains the old device for an existing volume, so use a fresh `PALWORLD_SERVER_VOLUME` name when migrating. Do not share the directory with other apps or expose it over SMB.

Validate without printing passwords, then build and start only this service.

```bash
docker compose -f app.yaml config --quiet
docker compose -f app.yaml up -d --build palworld
```

Alternatively, add `services/gaming/palworld/palworld.yaml` to the `include` list of your own master Compose file. It is a Linux symlink to `app.yaml`. Use one project consistently and keep the module's local `.env`. With a master project, run the service commands through that master, including the maintenance commands described below.

```bash
docker compose -f app.yaml ps
docker compose -f app.yaml logs --tail=60 palworld
docker stats --no-stream palworld
docker inspect -f '{{.HostConfig.Memory}} {{.HostConfig.MemoryReservation}} {{.HostConfig.MemorySwap}} {{.HostConfig.NanoCpus}}' palworld
```

First boot downloads Steam app 2394010. Look for a successful start and `server/Pal/Saved/SaveGames/` after playing. Health checks report process presence. Verify readiness with a real join and `/Save`. Confirm there is no existing `WorldOption.sav` overriding INI settings when importing a world. The image regenerates `Pal/Saved/Config/LinuxServer/PalWorldSettings.ini` from environment values. Apply edits by recreating the service with `up -d --build --force-recreate palworld`.

## Xbox, access and networking

`COMMUNITY=true` supplies `-publiclobby`. In Join Multiplayer Game, choose Community Servers, include password-protected results, search for `SERVER_NAME` and enter the player password. Use matching client/server builds and enable cross-network multiplayer in Xbox privacy settings. Pocketpair lists Steam, Xbox, PS5 and Mac in [CrossplayPlatforms](https://docs.palworldgame.com/settings-and-operation/configuration). The image's [Xbox guide](https://github.com/thijsvanloef/palworld-server-docker/blob/2.8.2/docusaurus/docs/getting-started/quick-setup-xbox.md) supersedes older Steam-only warnings. Do not rely on direct IP entry on Xbox. For unlisted play set `COMMUNITY=false` and use IP and port on clients with that feature.

| Default | Route |
| --- | --- |
| 8211/UDP | Game traffic. Keep the existing NetBird upstream. `PALWORLD_PORT` also sets PublicPort. |
| 27015/UDP | Community query per the image's [Compose example](https://github.com/thijsvanloef/palworld-server-docker/blob/2.8.2/compose.yaml). Keep the same port end to end for discovery. |
| 8212/TCP | REST for the image's save, backup and shutdown routines. Unpublished on the dedicated bridge. |
| 25575/TCP | RCON disabled and unpublished. |

Restrict host and router firewalls including IPv6. Keep other containers off this bridge. Host processes can reach bridge addresses. Never forward admin ports, route them through a proxy or use host networking. No inbound Steam client port range is required by this setup.

On the working NetBird route retain the current public endpoint and query settings. Do not add router forwards. For a separate direct-host installation only, leave `PUBLIC_IP` blank for automatic detection or specify the routable IPv4 if discovery advertises the wrong address. Compare router WAN and public addresses. Double NAT needs forwarding at both routers. A carrier address such as `100.64.0.0/10` may indicate CGNAT. Ask for a public IP or arrange a UDP-capable relay with matching advertised endpoints. Test externally because [hairpin NAT](https://docs.palworldgame.com/getting-started/deploy-community-server) affects local discovery.

For **open admission** keep both secrets in `.env` and explicitly merge the public override. This clears the effective game password for everyone. To close admission, repeat the second command without `-f overrides/public.yaml` and test rejection.

```bash
docker compose -f app.yaml -f overrides/public.yaml config --quiet
docker compose -f app.yaml -f overrides/public.yaml up -d --build --force-recreate palworld
```

## Gameplay profiles

The example uses unmodded normal multipliers with explicit host choices for incubation, workers and death drops. Copy one column's values into the corresponding keys in `.env`. Start small and benchmark before increasing worker counts.

| Key | Vanilla profile | Industrial farming | Effect |
| --- | --- | --- | --- |
| WORK_SPEED_RATE | 1.0 | 2.0 | Work speed |
| MONSTER_FARM_ACTION_SPEED_RATE | 1.0 | 2.5 | Ranch grazing production |
| COLLECTION_DROP_RATE | 1.0 | 2.0 | Resource yield |
| COLLECTION_OBJECT_HP_RATE | 1.0 | 1.0 | Resource node health |
| COLLECTION_OBJECT_RESPAWN_SPEED_RATE | 1.0 | 1.0 | Node respawn multiplier |
| PAL_CAPTURE_RATE | 1.0 | 1.5 | Capture multiplier |
| PAL_EGG_DEFAULT_HATCHING_TIME | 1.0 | 0.25 | Huge egg hours |
| PLAYER_STOMACH_DECREASE_RATE | 1.0 | 0.75 | Player hunger drain |
| PAL_STOMACH_DECREASE_RATE | 1.0 | 0.75 | Pal hunger drain |
| BASE_CAMP_WORKER_MAX_NUM | 15 | 20 | Pals per base, game maximum 50 |
| DEATH_PENALTY | Item | None | Drop unequipped items or nothing |
| IS_PVP, ENABLE_PLAYER_TO_PLAYER_DAMAGE, ENABLE_DEFENSE_OTHER_GUILD_PLAYER | False each | False each | PvE |

Other penalties are `ItemAndEquipment` and `All` (also drops party Pals). For [experimental PvP](https://docs.palworldgame.com/settings-and-operation/pvp), set all three PvP keys to `True`. Friendly fire has a separate switch. Review chest access and base defense before enabling. Compare [image settings](https://github.com/thijsvanloef/palworld-server-docker/blob/2.8.2/docusaurus/docs/getting-started/configuration/game-settings.md) with the actual game build, especially work speed.

## Capacity and recovery

On the four-core Xeon E3-1225 v3 with about 29 GB RAM, the defaults allow three CPU equivalents (quota, no pinning), 8 GiB hard memory and a 4 GiB soft reservation. Matching memory and total memory-plus-swap caps leave no swap allowance where cgroups enforce them. Expected inspect values are `8589934592 4294967296 8589934592 3000000000`. Check `docker info` for controller warnings. The reservation neither preallocates RAM nor predicts usage.

[Pocketpair recommends four or more cores and lists 16 GB memory](https://docs.palworldgame.com/getting-started/requirements), with 8 GB bootable at higher crash risk. Plan for multi-GiB use approaching the cap as terrain, bases, workers and concurrent players grow. These conservative host limits may cause lag or OOM even with four players. Measure actual peaks, including during backup. The host has roughly 21 GB left at the game cap before other workloads.

For a crash inspect `docker inspect -f '{{.State.OOMKilled}} {{.State.ExitCode}} {{.RestartCount}}' palworld` and Debian kernel logs with `journalctl -k`. Exit 137 alone does not prove OOM. `unless-stopped` can restart an exited container, but an unhealthy live container needs investigation. Stop a restart loop, preserve saves, reduce workers or players and keep the 8 GiB cap. Recreate, verify limits and check the latest world. Restore if damaged.

See [maintenance and rollback](operations/README.md) and the [administrator command reference](admin/README.md).

## Validation scope

Run `python3 validate.py` from this folder for offline model checks and `python3 tests/validate.py` from the repository root for the catalog matrix. Both use disposable values.

The cloud tests built the revised Linux loader and admin images, checked relocations and exercised the image entrypoint with a stand-in launcher. The native self-read preflight failed in this cloud environment. The isolated Palladium image and Lua dispatch tests use a stand-in launcher and mocked engine operations. No Unreal or Xbox session ran in the cloud. See the [evidence and remaining checks](troubleshooting/README.md).
