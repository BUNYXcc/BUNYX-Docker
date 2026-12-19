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
            text=True, env={"PATH": os.environ["PATH"], "HOME": os.environ["HOME"], **values}
        )
        if missing:
            assert result.returncode and missing in result.stderr, missing
            return
        result.check_returncode()
        return json.loads(result.stdout)["services"]["palworld"]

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
    for mode in ("loader", "admin", "palladium"):
        custom = render("app.yaml", PALWORLD_MODE=mode, PALWORLD_MEMORY="14g", **credentials)
        assert custom["build"]["target"] == mode
        assert int(custom["mem_limit"]) == int(custom["memswap_limit"]) == 14 * 2**30
    public = render("app.yaml", "overrides/public.yaml", **credentials)
    assert public["environment"]["SERVER_PASSWORD"] == ""
    assert public["environment"]["ADMIN_PASSWORD"] == "dummy-admin"
    assert public["ports"] == service["ports"]
    for mode in ("loader", "admin", "palladium"):
        trial = render("app.yaml", "overrides/trial.yaml", **credentials,
                       PALWORLD_MODE=mode,
                       PALWORLD_TRIAL_VOLUME="palworld-check", PALWORLD_TRIAL_PATH=folder)
        assert trial["build"]["args"]["VERSION"] == "v2.8.2-linux" and trial["build"]["target"] == mode
        assert trial["restart"] == "no" and trial["ports"] == service["ports"]
        assert trial["image"] == "bunyx-palworld-trial:local"
        assert [(v["source"], v["target"]) for v in trial["volumes"]] == [("palworld-trial", "/palworld")]
        assert trial["environment"]["MOD_UPDATE_ON_BOOT"] == "false"
        assert trial["environment"]["LOG_FILTER_ENABLED"] == "false"
        for key in ("cpus", "mem_limit", "memswap_limit", "mem_reservation"):
            assert service[key] == trial[key]
    print("Palworld Compose checks passed")
