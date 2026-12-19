"""Exercise the private trial configuration with synthetic identities only."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

deploy = Path(__file__).resolve().parent
module = deploy.parent.parent
with tempfile.TemporaryDirectory() as work:
    root = Path(work)
    private = root / "private"
    private.mkdir(mode=0o700)
    lab = root / "palworld-test-offline"
    lab.mkdir(mode=0o700)
    (lab / "bridge").mkdir(mode=0o700)
    (private / "art").mkdir()
    for file in ("fullchain.pem", "outpost-ca.pem", "privkey.pem"):
        (private / file).write_text("fixture")
    uid, gid = str(os.getuid() or 99), str(os.getgid() or 100)
    if os.getuid() == 0:
        os.chown(lab / "bridge", int(uid), int(gid))
    fake = root / "docker"
    fake.write_text("""#!/bin/bash
case "$*" in
  "inspect "*Mounts*) echo "$LAB/bridge" ;;
  "inspect "*State*) echo true ;;
  "inspect "*PUID*) echo "PUID=$USER_ID" ;;
  "inspect "*PGID*) echo "PGID=$GROUP_ID" ;;
  "inspect "*TRIAL*) echo PALTOOLS_TRIAL=true ;;
  "inspect "*BRIDGE*) echo PALTOOLS_BRIDGE=/bridge ;;
  "inspect "*ADMINS*) echo PALWORLD_PALLADIUM_ADMINS=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA ;;
  "compose "*config*|"compose "*gateway*"-t") exit 0 ;;
  "compose "*up*) touch "$LAB/started" ;;
  "compose "*ps*) exit 0 ;;
  *) exit 1 ;;
esac
""")
    fake.chmod(0o700)
    (root / "ip").write_text("#!/bin/sh\necho '1: wt0 inet 100.77.8.9/16'\n")
    (root / "ip").chmod(0o700)

    def prepare(ip, upstream="192.168.1.4", allowed=False):
        (private / "dashboard.env").write_text(
            f"PALTOOLS_NETBIRD_IP={ip}\nOUTPOST_IP={upstream}\nOUTPOST_PORT=9443\n"
            "PALTOOLS_NAME=paltools.example.com\nOUTPOST_NAME=auth.example.com\n"
            "PALTOOLS_NETBIRD_INTERFACE=wt0\nPALTOOLS_AUTHENTIK_UID=owner\n"
        )
        env = dict(PATH=work + os.pathsep + os.environ["PATH"], LAB=str(lab), USER_ID=uid, GROUP_ID=gid)
        result = subprocess.run(["bash", deploy / "dashboard.sh", "up", lab, private],
                                capture_output=True, cwd=module, env=env)
        assert (result.returncode == 0) == (lab / "started").exists() == allowed, result.stderr

    for address in ("", "0.0.0.0", "8.8.8.8", "100.77.8.10", "100.128.0.1", "127.0.0.1"):
        prepare(address)
    prepare("100.77.8.9", "1.1.1.1")
    prepare("100.77.8.9", allowed=True)
    config = (lab / "nginx.conf").read_text()
    assert "proxy_pass_request_headers off" in config and "auth_request /outpost.goauthentik.io" in config
    assert "X-Authentik-Uid $auth_uid" in config and "$http_x_authentik" not in config
    assert "100.64.0.0/10 1" in config and "proxy_ssl_verify on" in config
    assert "__KEY__" not in config and "paltools.example.com:8443" in config
    assert "return 403" in config and "proxy_next_upstream off" in config
    assert "proxy_ssl_name auth.example.com" in config

    # Real CLI, config rendering only. Keep production environment files out.
    common = {k: os.environ[k] for k in ("PATH", "HOME", "DOCKER_CONFIG") if k in os.environ}
    env = dict(common, TRIAL_LAB=str(lab), TRIAL_PRIVATE=str(private), TRIAL_UID=uid,
               TRIAL_GID=gid, TRIAL_OWNER="A" * 32, PALTOOLS_AUTHENTIK_UID="owner",
               PALTOOLS_NAME="paltools.example.com", PALTOOLS_NETBIRD_IP="100.77.8.9")

    def render(files, values):
        args = ["docker", "compose", "-p", "offline-check"]
        for file in files:
            args.extend(["-f", file])
        return json.loads(subprocess.check_output([*args, "config", "--format", "json"], cwd=root, env=values))

    model = render([deploy / "dashboard.compose"], env)
    api, gateway = model["services"]["api"], model["services"]["gateway"]
    assert not api.get("ports") and set(api["networks"]) == {"backend"} and model["networks"]["backend"]["internal"]
    assert len(gateway["ports"]) == 1
    listener = gateway["ports"][0]
    assert listener["host_ip"] == "100.77.8.9" and listener["published"] == "8443" and listener["protocol"] == "tcp"
    for service in (api, gateway):
        assert service["read_only"] and service["cap_drop"] == ["ALL"] and service["labels"]["traefik.enable"] == "false"
        assert not any("docker.sock" in v["source"] or v["target"] == "/palworld" for v in service["volumes"])

    shutil.copy(module / "app.yaml", root)
    shutil.copy(module / ".env.example", root / ".env")
    (root / "config").mkdir()
    game = render(["app.yaml", module / "overrides/trial.yaml", deploy / "bridge.compose"],
                  dict(common, PALWORLD_PASSWORD="dummy", PALWORLD_ADMIN_PASSWORD="dummy-admin",
                       PALWORLD_MODE="paltools", PALWORLD_TRIAL_NETWORK="original",
                       PALWORLD_TRIAL_VOLUME="test", PALWORLD_TRIAL_PATH=str(lab / "server"),
                       PALTOOLS_MAILBOX=str(lab / "bridge")))["services"]["palworld"]
    assert game["environment"]["PALTOOLS_BRIDGE"] == "/bridge"
    assert {v["target"]: v["source"] for v in game["volumes"]} == {
        "/bridge": str(lab / "bridge"), "/palworld": "palworld-trial"}
    assert not game.get("ports")
    print("Dashboard guards, dedicated network and isolated trial mounts passed")
