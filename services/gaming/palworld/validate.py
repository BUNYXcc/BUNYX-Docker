"""Check the Palworld Compose contract offline with disposable credentials."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

source = Path(__file__).resolve().parent
with tempfile.TemporaryDirectory() as folder:
    root = Path(folder)
    for name in ("app.yaml", "palworld.yaml", "overrides/public.yaml", "overrides/trial.yaml"):
        (root / name).parent.mkdir(exist_ok=True)
        shutil.copy(source / name, root / name)
    (root / "config").mkdir()
    shutil.copy(source / ".env.example", root / ".env")

    def render(*files, missing=None, **values):
        args = ["docker", "compose", "-p", "palworld-check"]
        for file in files:
            args.extend(["-f", file])
        result = subprocess.run(
            args + ["config", "--format", "json"], cwd=root, capture_output=True,
            text=True, env={**{k: os.environ[k] for k in ("PATH", "HOME", "DOCKER_CONFIG") if k in os.environ}, **values}
        )
        if missing:
            assert result.returncode and missing in result.stderr, missing
            return
        result.check_returncode()
        model = json.loads(result.stdout)
        if "overrides/trial.yaml" in files:
            net = model["networks"]["palworld_network"]
            assert net["name"] == "existing-private-bridge" and net["external"] and not net.get("ipam")
        return model["services"]["palworld"]

    credentials = dict(PALWORLD_PASSWORD="dummy-game", PALWORLD_ADMIN_PASSWORD="dummy-admin")
    for key in credentials:
        render("app.yaml", missing=key, **{**credentials, key: ""})
    service = render("app.yaml", **credentials)
    assert service == render("palworld.yaml", **credentials)
    assert service["build"]["target"] == "vanilla"
    assert float(service["cpus"]) == 3
    assert int(service["mem_limit"]) == int(service["memswap_limit"]) == 8 * 2**30
    assert int(service["mem_reservation"]) == 4 * 2**30
    assert {(p["target"], p["protocol"]) for p in service["ports"]} == {(8211, "udp"), (27015, "udp")}
    env = service["environment"]
    assert env["SERVER_PASSWORD"] == "dummy-game" and env["ADMIN_PASSWORD"] == "dummy-admin"
    assert env["PLAYERS"] == "4" and env["COMMUNITY"] == "true"
    assert env["CROSSPLAY_PLATFORMS"] == "(Steam,Xbox,PS5,Mac)"
    assert env["RCON_ENABLED"] == "False" and env["IS_PVP"] == "False"
    assert env["AUTO_UPDATE_ENABLED"] == env["UPDATE_ON_BOOT"] == "false"
    for mode in ("loader", "admin", "palladium", "palladium-give"):
        custom = render("app.yaml", PALWORLD_MODE=mode, PALWORLD_MEMORY="14g", **credentials)
        assert custom["build"]["target"] == mode
        assert int(custom["mem_limit"]) == int(custom["memswap_limit"]) == 14 * 2**30
    public = render("app.yaml", "overrides/public.yaml", **credentials)
    assert public["environment"]["SERVER_PASSWORD"] == ""
    assert public["environment"]["ADMIN_PASSWORD"] == "dummy-admin"
    assert public["ports"] == service["ports"]
    for mode in ("loader", "admin", "palladium", "palladium-give"):
        trial = render("app.yaml", "overrides/trial.yaml", **credentials,
                       PALWORLD_MODE=mode, PALWORLD_TRIAL_NETWORK="existing-private-bridge",
                       PALWORLD_TRIAL_IMAGE="bunyx-palladium-give:local" if mode == "palladium-give" else "",
                       PALWORLD_TRIAL_VOLUME="palworld-check", PALWORLD_TRIAL_PATH=folder)
        assert trial["build"]["args"]["VERSION"] == "v2.8.2-linux" and trial["build"]["target"] == mode
        assert trial["restart"] == "no" and not trial.get("ports")
        assert trial["image"] == ("bunyx-palladium-give:local" if mode == "palladium-give" else "bunyx-palworld-trial:local")
        assert [(v["source"], v["target"]) for v in trial["volumes"]] == [("palworld-trial", "/palworld")]
        assert trial["environment"]["MOD_UPDATE_ON_BOOT"] == "false"
        assert trial["environment"]["LOG_FILTER_ENABLED"] == "false"
        assert trial["environment"]["ENABLE_GAMEDATA_API"] == "false"
        assert "PALTOOLS_TRIAL" not in trial["environment"]
        for key in ("cpus", "mem_limit", "memswap_limit", "mem_reservation"):
            assert service[key] == trial[key]
    print("Palworld Compose checks passed")

    # Exercise trial.sh against a fake Docker CLI. No real host, container,
    # production mount or .env is used by these cases.
    shutil.copy(source / "trial.sh", root)
    (root / "config/check-loader.py").touch()
    lab = root / "palworld-test-synthetic"
    server = lab / "server"
    live = root / "original"
    live.mkdir()
    (server / "Pal/Saved/SaveGames").mkdir(parents=True)
    (server / "PalServer.sh").touch(mode=0o700)
    (server / "steamapps").mkdir()
    manifest = server / "steamapps/appmanifest_2394010.acf"
    manifest.write_text('"buildid" "27199143"')
    fake = root / "docker"
    fake.write_text('''#!/bin/bash
case "$*" in
  "container inspect palworld-trial"|"volume inspect palworld-test-synthetic") exit 1 ;;
  "container inspect palworld-palladium-hold") test -n "$HELD" ;;
  "inspect "*Mounts*palworld-palladium-hold) echo held ;;
  "volume inspect "*held) echo "$HELD" ;;
  "inspect "*Status*) echo "$STATE" ;;
  "inspect "*Mounts*) echo original ;;
  "volume inspect "*) echo "$LIVE" ;;
  "inspect "*NetworkSettings*) echo "$BRIDGE" ;;
  "network inspect "*) echo bridge ;;
  "inspect "*QUERY_PORT*) echo QUERY_PORT=27016 ;;
  "inspect "*PUBLIC_PORT*) echo PUBLIC_PORT=8212 ;;
  "inspect "*PortBindings*) echo "$BINDINGS" ;;
  "compose "*build*) exit 0 ;;
  "run --rm "*) exit "$CHECK" ;;
  "compose "*run*)
    echo "$PALWORLD_TRIAL_NETWORK $PALWORLD_MEMORY $PALWORLD_RESERVATION $PALWORLD_CPUS" > started
    echo "$PALWORLD_TRIAL_IMAGE $*" >> started ;;
  *) exit 1 ;;
esac
''')
    fake.chmod(0o700)
    game = "8211/udp|100.100.2.3|8212"
    ports = game + "\n27016/udp|192.168.1.2|27018"

    def launch(mode="palladium-give", accept=False, **overrides):
        started = root / "started"
        started.unlink(missing_ok=True)
        env = dict(PATH=folder, STATE="exited", LIVE=str(live), BRIDGE="private-net", CHECK="0", BINDINGS=ports)
        # Only the stub may resolve as docker. Shell utilities come from the host.
        env["PATH"] += os.pathsep + os.environ["PATH"]
        result = subprocess.run(["bash", "trial.sh", mode, lab], cwd=root, capture_output=True,
                                env={**env, **overrides})
        assert (result.returncode == 0) == started.exists() == accept, result.stderr
        if accept:
            command = started.read_text()
            assert command.startswith("private-net 8g 4g 3\n")
            assert "--service-ports" not in command
            assert ("bunyx-palladium-give:local" in command) == (mode == "palladium-give")
            return command

    assert "--publish 192.168.1.2:27018:27016/udp" in launch(accept=True)
    assert "PALGIFT_TRACE=off" in launch(accept=True)
    assert "PALGIFT_TRACE=player" in launch(accept=True, PALGIFT_TRACE="player")
    assert "PALGIFT_TRACE" not in launch("palladium", accept=True, PALGIFT_TRACE="request")
    launch(PALGIFT_TRACE="unknown")
    single = launch(accept=True, BINDINGS=game)
    assert single.count("--publish") == 1 and "--publish 100.100.2.3:8212:8211/udp" in single
    launch("palladium", accept=True, BINDINGS="8211/udp||8212")
    launch(STATE="running")
    launch(LIVE=str(server))
    launch(HELD=str(server))
    launch(HELD=str(live), accept=True)
    saved = server / "Pal/Saved"
    link = saved / "shared"
    link.symlink_to(live)
    launch()
    link.unlink()
    link.hardlink_to(manifest)
    launch()
    link.unlink()
    launch(CHECK="1")
    launch(BRIDGE="bridge")
    launch(BRIDGE="private-net\nextra-net")
    for unsafe in ("8211/udp||8212", "8211/udp|0.0.0.0|8212", "8211/udp|8.8.8.8|8212",
                   ports + "\n8212/tcp|127.0.0.1|8212", ports + "\n" + game, "27016/udp|127.0.0.1|27016"):
        launch(BINDINGS=unsafe)
    print("Palworld isolated trial checks passed")
