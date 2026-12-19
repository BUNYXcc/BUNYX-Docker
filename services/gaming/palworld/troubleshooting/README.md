# Native UE4SS on Palworld 1.1.0.106683

**Current recommendation** — preserve the [confirmed Palladium installation](../palladium/README.md) and use [palladium-give only on the isolated world](../palladium/give/README.md). Keep vanilla as a recovery option. The following incident predates the working setup. The founder verified native gameplay and Xbox crossplay through the NetBird UDP Reverse Proxy. With v1.0.2 the banner appeared, then the process repeatedly aborted after about 30 seconds. Docker reported `OOMKilled=false`. No UE4SS log or game crash report was found. AdminCommands was absent. The exact failing stack on this host is unknown.

**Subsequent founder tests** — the native GH1 preflight passed on the target host, 99/99 indices verified, UE4SS reached its event loop and Xbox gameplay worked in loader-only mode. The later [dkoz UDP stall](../admin/README.md#dkoz-udp-stall) cleared on returning to loader-only. Keep that working installation. The older crash analysis below concerns the superseded loader.

**PalTools at `cf71046`** reached gameplay but failed all command checks. See the [separate bootstrap investigation and private evidence procedure](https://github.com/BUNYXcc/BUNYX-Docker/blob/86cad5fb0f2fc75402a4b0d34e726997f8b57aa3/services/gaming/palworld/paltools/bootstrap/README.md) before troubleshooting the older loader incident.

## What the source and upstream reports establish

1. **Preload and timing.** The image starts its native launcher as steam. We apply `LD_PRELOAD` only to the final `PalServer.sh` invocation and its children. The [old entrypoint](https://github.com/BlackBookOfficial/ue4ss-linux-palworld/blob/4bf136e/UE4SS/src/main_linux.cpp) filters helpers, prints its banner, sleeps for 30 seconds and then constructs UE4SS. A banner establishes library entry. It says nothing about engine hooks. The fixed delay explains the timing better than an arbitrary scan timeout.
2. **Early abort.** [Issue #1](https://github.com/BlackBookOfficial/ue4ss-linux-palworld/issues/1) records two failures on an older game build. Headless GUI setup faulted with SIGSEGV. With GUI off, a debugger traced SIGABRT through `SettingsManager::deserialize`, `std::stoll`, exception unwinding and the Steam library's interposed `__gxx_personality_v0`. An abort during unwinding can defeat a surrounding catch. The old package had empty engine version values and a hexadecimal hook offset. In [issue #11](https://github.com/BlackBookOfficial/ue4ss-linux-palworld/issues/11) the same release archive as our original pin produced repeated 30-second aborts and no log even with consoles off. Our original image excluded bundled example mods. These reports describe a close match, not a local backtrace.
3. **Why no log.** The [constructor](https://github.com/BlackBookOfficial/ue4ss-linux-palworld/blob/4bf136e/UE4SS/src/UE4SSProgram.cpp#L389-L428) deserializes settings before enabling its crash dumper and opening the file logger. The library lives in `ue4ss/` relative to the image working directory, outside the persistent save mount. A recreation discards its logs. The trial sets `UE4SS_DEBUG=1` for early stderr, `DebugLogLevel = 1` for later messages and disables image log filtering. Docker log rotation does not cap UE4SS files.
4. **Engine discovery.** Stale FName find-or-add signatures can return None for constructed names. FName-to-string conversion is a separate path. Neither is proven to supply the bad numeric setting. Treat settings parsing and later name lookup as separate failure stages. Even after the parser fix, rejected object addresses, incorrectly split package paths, stale engine tick targets and failed Kismet lookups can prevent hooks from working.
5. **Dependencies.** The old loader needed libX11, glibc, libstdc++, libgcc and libm. The old `ldd -r` also found an unresolved lazy `ps_scan`. No binding error from the incident proves that caused SIGABRT. GH1 replaces this external reference with a Linux error path if a native resolver is missing. Its library resolved under `ldd -r` in the pinned Linux image. Passing relocation checks cannot verify game signatures.

## Is rebuilding enough?

| Source | Finding |
| --- | --- |
| BlackBookOfficial [v1.0.2](https://github.com/BlackBookOfficial/ue4ss-linux-palworld/releases/tag/v1.0.2-palworld-linux), `4bf136e` | The old tag predates the [nonthrowing parser](https://github.com/BlackBookOfficial/ue4ss-linux-palworld/pull/2). Rebuilding that tag keeps the bug. |
| BlackBookOfficial [linux-native at 2397c7b](https://github.com/BlackBookOfficial/ue4ss-linux-palworld/tree/2397c7b1ce2841fd6526b8d8110cd008c90a6316) | Includes numeric parsing, object address filtering fixes, UE5 KismetSystemLibrary lookup and EngineTick corrections. The find-or-add wrapper signature is unchanged from the tag. [Issue #20](https://github.com/BlackBookOfficial/ue4ss-linux-palworld/issues/20) reports a source build with compiler adaptations still selected the wrong object array on 1.1, flooded SIGSEGV messages and stalled before Lua. |
| Qiiks [v1.0.4](https://github.com/Qiiks/ue4ss-linux-palworld/releases/tag/v1.0.4-palworld-linux) | Additional FName safeguards. An Unraid tester still reported the 1.1 iteration failure after the FName scan recovered. Use its headless settings, layout and shared helpers only. |
| CptCappi [GH1 experimental release](https://github.com/CptCappi/ue4ss-linux-palworld/releases/tag/v1.0.4-gh1-exp.1), `9b25d9f` | The new trial pins its standalone CI library by SHA-256. An [Unraid test on 27199143](https://github.com/BlackBookOfficial/ue4ss-linux-palworld/issues/20#issuecomment-7857219153) reached the event loop, registered Lua hooks and answered `!help` with Palladium. That was a different container and mod, with a LAN client. No Xbox or dkoz grant result follows from it. |

The [GH1 scanner](https://github.com/CptCappi/ue4ss-linux-palworld/blob/9b25d9f68c5c927d5ca6cd5dec951fa006a31b3f/UE4SS/src/UE4SSProgram.cpp#L1008-L1052) checks writable main executable segments and requires a unique candidate with at least 95 of 99 object indices matching. It uses `process_vm_readv` on itself. GH1 also changes outer-chain lookup and reserves FName output space before engine conversion to avoid mismatched allocation. We omit old signature scripts and address INIs, retain layout metadata, disable GUI and hot reload, and use three scan threads. Do not copy addresses from another build.

The release [build workflow](https://github.com/CptCappi/ue4ss-linux-palworld/blob/9b25d9f68c5c927d5ca6cd5dec951fa006a31b3f/.github/workflows/linux-release.yml) identifies the toolchain and recursive submodules. For a source comparison on a separate Ubuntu 24.04 builder with those dependencies and stable Rust installed, use the exact revision. Keep the published digest pin until a replacement is independently reviewed and tested.

```bash
git clone --no-checkout https://github.com/CptCappi/ue4ss-linux-palworld.git gh1-source
cd gh1-source
git checkout --detach 9b25d9f68c5c927d5ca6cd5dec951fa006a31b3f
git submodule update --init --recursive
CC=gcc CXX=g++ cmake -B build_linux -G Ninja -DCMAKE_BUILD_TYPE=Game__Dev__Linux64 -DUE4SS_GUI_ENABLED=ON -DUE4SS_INPUT_ENABLED=OFF -DUE4SS_PROFILERS=OFF
cmake --build build_linux --target UE4SS --parallel 2
find build_linux -name libUE4SS.so -type f -exec ldd -r {} \;
```

Cloud checks used the pinned CI artifact. We separately compiled the integer readers from all three source revisions with a counter in the old catch clause. Empty and None values threw on the old tag, and `0x28` became zero. Both newer readers returned defaults without throwing and parsed 40. This isolates parsing without Steam interposition. The image builds and mock entrypoint tests passed. The cloud container returned `ENOSYS` on GH1's self-read, so it **failed the new preflight**. No full source build, game hooks, command effects or modded client session were verified here.

## Immediate vanilla recovery

If the original is still crash-looping with the old loader, stop that service first. Keep the verified backup. From the standalone module, preserve a private copy of the current environment outside the repository. This block restores the base Linux mode without replacing saves or changing UDP settings. Check that the existing data path and named volume still point to the original world before recreating.

```bash
umask 077
docker stop -t 120 palworld
volume=$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/palworld"}}{{.Name}}{{end}}{{end}}' palworld)
live=$(docker volume inspect -f '{{.Options.device}}' "$volume")
test -d "$live/Pal/Saved/SaveGames" && test -f "$live/PalServer.sh" && test -s "$live/steamapps/appmanifest_2394010.acf"
printf 'Verify volume %s and directory %s against .env before continuing\n' "$volume" "$live"
```

Stop if the check fails. Use the following only after confirming the original mount and keeping a copy of the local settings.

```bash
saved_env=$(mktemp "$(dirname "$live")/palworld-settings-XXXXXXXX") &&
cp .env "$saved_env" &&
sed -i -E '/^(PALWORLD_MODE|PALWORLD_MEMORY|PALWORLD_CPUS)=/d' .env &&
printf '\nPALWORLD_MODE=vanilla\nPALWORLD_MEMORY=8g\nPALWORLD_CPUS=3\n' >> .env &&
unset PALWORLD_MODE PALWORLD_MEMORY PALWORLD_CPUS &&
docker compose -f app.yaml config --quiet &&
docker compose -f app.yaml up -d --no-deps --build --force-recreate palworld
```

Verify the original world and ingress before testing anything else. Skip recovery on a known-good server. The generic base file publishes wildcard UDP bindings. Never recreate an installation with private port or subnet overrides from the base file alone.

## Prepare a private copy

Run these Bash commands from `services/gaming/palworld/` on the Docker host in one maintenance session. Keep the verified pre-modification backup off the server. Use the same Compose project and existing private `.env`. The commands assume the standalone module, the original `palworld` container and the bind-backed volume. Keep the existing NetBird UDP upstreams, public address, game/query ports, passwords and world options. Do not open additional ports. Reserve the existing route for authorized testers only. Trials share the original ports and must never run alongside the original server.

First check the candidate **without mounting any game data or stopping vanilla**. This runs as the image's steam user. If it fails, leave vanilla in service. Do not disable seccomp, add tracing privileges or switch to a privileged container.

```bash
docker build --target loader --build-arg VERSION=v2.8.2-linux -t bunyx-palworld-trial:local config &&
docker run --rm -i --network none --user steam --entrypoint python3 bunyx-palworld-trial:local - < config/check-loader.py
```

Once it passes, run `/Save` if the game is available. Stop on any error. This creates an independent full copy on the same private share. Ensure there is room for the installation, saves and diagnostics. The copy must come from a known good stopped world. If the source is damaged, restore the verified backup to a separate staging path first.

```bash
set -euo pipefail
umask 077
volume=$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/palworld"}}{{.Name}}{{end}}{{end}}' palworld)
live=$(docker volume inspect -f '{{.Options.device}}' "$volume")
test -d "$live/Pal/Saved/SaveGames"
grep -E '"buildid"[[:space:]]+"27199143"' "$live/steamapps/appmanifest_2394010.acf"
lab=$(mktemp -d "$(dirname "$live")/palworld-test-XXXXXXXX")
printf 'Keep this private trial path for recovery: %s\n' "$lab"
cp -p .env "$lab/original.env"
docker inspect -f '{{.Image}}' palworld > "$lab/original-image"
docker logs --tail 3000 palworld > "$lab/original.log" 2>&1
docker stop -t 120 palworld
test "$(docker inspect -f '{{.State.Status}}' palworld)" = exited
mkdir "$lab/server"
cp -a "$live/." "$lab/server/"
```

Record the printed path. In a fresh shell set `lab` to that exact directory. Never point a trial at live storage. The helper uses a different volume and image, disables automatic restart, and repeats the preflight. The `run` container publishes the original UDP ports. The same `.env` drives settings regeneration. Leave the working base mode unchanged.

```bash
bash trial.sh loader "$lab"
docker inspect -f '{{.HostConfig.Memory}} {{.HostConfig.MemorySwap}} {{.HostConfig.NanoCpus}} {{.HostConfig.RestartPolicy.Name}}' palworld-trial
docker port palworld-trial
docker stats --no-stream palworld-trial
```

Expect `8589934592 8589934592 3000000000 no` and only the original UDP mappings. Ensure NetBird still targets the same Docker host and ports. If ingress depends on the original container identity, stop the trial and keep the existing route unchanged.

## Diagnose each stage

Allow at least 90 seconds unless errors appear first. Keep logs private. Capture even an exited trial before removal. Set `stage=palladium` for the second pass.

```bash
stage=loader
docker inspect -f '{{.State.Status}} exit={{.State.ExitCode}} oom={{.State.OOMKilled}}' palworld-trial
docker logs --timestamps --tail 5000 palworld-trial > "$lab/$stage-console.log" 2>&1
workdir=$(docker inspect -f "{{.Config.WorkingDir}}" palworld-trial)
docker cp "palworld-trial:$workdir/ue4ss/UE4SS.log" "$lab/$stage-UE4SS.log" || echo "No file log. Inspect early stderr."
grep -Ei 'library path|deserializ|GUObjectArray|Kismet|FName|Event loop start|limited mode|REFUSED|sig=11|EnterChat_Receive|Palladium|AdminCommands|Bunyx|Hooks registered|abort|undefined symbol' "$lab/$stage-"*.log | tail -80 || true
```

- Missing banner or wrong path — inspect the final launcher and mapped library on a running trial. Loader messages for shell helpers alone are insufficient.
- Abort at deserialization — confirm the standalone hash, writable image directory and clean settings. A missing file can also mean a wrong directory or permissions.
- After parsing — look for a validated GUObjectArray, FName resolution, Kismet lookup and `Event loop start`. Stop immediately on repeated signals, limited mode, missing resolvers, a stuck `Need to construct`, or a refused essential hook. A healthy server process alone does not prove initialization.
- Startup arguments — retain `-publiclobby`, ports, threading flags and `-NoMods`. The latter disables the game's mod system. ELF preload occurs before game flag handling. There is no evidence that changing those arguments repairs this abort. Compare the actual launcher with vanilla before considering further experiments.

```bash
docker exec -u steam palworld-trial bash -ec '
  test -w ue4ss
  sha256sum ue4ss/libUE4SS.so
  grep -E "^(DebugLogLevel|ConsoleEnabled|GuiConsoleEnabled|SigScannerNumThreads)" ue4ss/UE4SS-settings.ini
  grep -F LD_PRELOAD start.sh
  pid=$(pgrep -f "^.*/PalServer-Linux-Shipping " | head -1)
  grep -m1 libUE4SS.so "/proc/$pid/maps"
'
```

## Try Palladium and return to GH1

Use an isolated loader trial prepared above. If that trial is already running, reuse its exact private `lab` path and skip the copy. Keep the original stopped. With the trusted tester online, follow [Palladium authorization](../palladium/README.md#authorize-only-trusted-players) to identify the player and edit only the local allowlist. Collect the loader diagnostics. Stop and remove only the disposable container. This retains its copied game directory and runs the new target in its place.

```bash
docker stop -t 120 palworld-trial
docker rm palworld-trial
bash trial.sh palladium "$lab"
```

Repeat diagnostics with `stage=palladium` and perform the [Xbox acceptance checks](../palladium/README.md#xbox-acceptance-checks). Watch the receive queue both before joining and during commands. A running container or a registered hook is insufficient. Keep logs private. On a stall collect evidence before removal, then repeat the following commands to resume the **loader-only trial**. Never copy test rewards to the original world.

```bash
docker stop -t 120 palworld-trial
docker rm palworld-trial
bash trial.sh loader "$lab"
```

If no trial container was created, skip stop and removal. The preflight must still pass for the loader trial.

**Rollback after either trial** — collect diagnostics first. Skip the trial stop/removal if no trial exists. The original volume was never migrated. Do not copy trial progress back.

```bash
if docker container inspect palworld-trial >/dev/null 2>&1; then
  docker stop -t 120 palworld-trial
  docker rm palworld-trial
fi
```

Resume the original verified Palladium, vanilla or loader-only container. If the original was still a failing modded container, follow [immediate vanilla recovery](#immediate-vanilla-recovery) instead.

```bash
docker start palworld
docker inspect -f '{{range .Mounts}}{{if eq .Destination "/palworld"}}{{.Name}}{{end}}{{end}}' palworld
docker port palworld
```

Compare the volume name with `$volume`, confirm the original world and Xbox join, and verify the expected mode. Only vanilla should lack a preload banner. If the original save itself needs recovery, use the [offline restore procedure](../operations/README.md#restore-and-rollback).

## Mode selection

The confirmed `palladium` target retains both original modules. The separate `palladium-give` target appends PalGift through the existing list and leaves all framework scripts intact. Keep `admin` for dkoz investigation only. The helper uses the existing bridge and stopped container’s UDP settings, supports a single private game binding plus optional query binding, and leaves the original container intact.
