"""Synthetic Debian preflight, owner policy and Compose tests. No live settings."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
from unittest.mock import patch
import dashboard as d

deploy = Path(__file__).resolve().parent
module = deploy.parent.parent
host, owner, other = "100.77.8.9", "100.77.8.7", "100.77.8.8"
peers = [{"id": k, "ip": v} for k, v in (("server", host), ("owner", owner), ("other", other))]
groups = [{"id": k, "peers": [{"id": k}]} for k in ("server", "owner", "other")]
rule = dict(enabled=True, action="accept", protocol="tcp", ports=["443"], bidirectional=False,
            sources=[{"id": "owner"}], destinations=[{"id": "server"}])


def denied(fn, *args):
    try:
        fn(*args)
    except (KeyError, ValueError, TypeError):
        return
    raise AssertionError("An unsafe deployment passed preflight")


with tempfile.TemporaryDirectory() as work:
    root = Path(work)
    private = root / "private"
    private.mkdir(mode=0o700)
    lab = root / "palworld-test-offline"
    lab.mkdir(mode=0o700)
    (lab / "bridge").mkdir(mode=0o700)
    key = lab / "bridge.key"
    key.write_text("b" * 64 + "\n")
    key.chmod(0o400)
    (private / "art").mkdir()
    uid, gid = os.getuid() or 99, os.getgid() or 100
    for path in (lab / "bridge", key):
        os.chown(path, uid, gid)
    sample = dict(PALTOOLS_NAME="tools.example.com", PALTOOLS_NETBIRD_IP=host,
                  PALTOOLS_NETBIRD_INTERFACE="wt0", PALTOOLS_OWNER_PEERS=owner, TRAEFIK_NETWORK="private-proxy",
                  TRAEFIK_CONTAINER="traefik", TRAEFIK_ENTRYPOINT="websecure", PALTOOLS_AUTH_MODE="trusted",
                  NETBIRD_MANAGEMENT_HOST="management.example.com")

    def write(**settings):
        (private / "dashboard.env").write_text("".join(f"{k}={v}\n" for k,v in (sample | settings).items()))

    for invalid in ("", "100.64.0.0/10", host, "0.0.0.0", "203.0.113.4", "192.168.1.2", "127.0.0.1"):
        write(PALTOOLS_OWNER_PEERS=invalid)
        denied(d.read_settings, private)
    for mode in ("", "unknown", "authentik"):
        write(PALTOOLS_AUTH_MODE=mode)
        denied(d.read_settings, private)
    write(PALTOOLS_AUTHENTIK_UID="unexpected")
    denied(d.read_settings, private)

    def policies(*rules):
        return [dict(enabled=True, rules=list(rules))]

    for bad in ([], policies(rule | {"enabled": False}), policies(rule | {"ports": ["80"]}),
                policies(rule, rule | {"sources": [{"id":"other"}], "protocol":"all"}),
                policies(rule, rule | {"sources":[{"id":"server"}], "destinations":[{"id":"other"}],
                                       "bidirectional": True, "ports":[], "port_ranges":[{"start":1,"end":500}]})):
        denied(d.verify_policy, sample, peers, groups, bad)
    d.verify_policy(sample, peers, groups, policies(rule))
    denied(d.verify_policy, sample, peers, groups + [{"id":"owner","peers":peers}], policies(rule))

    common = {k: os.environ[k] for k in ("PATH", "HOME", "DOCKER_CONFIG") if k in os.environ}
    def render(files, values):
        args = ["docker", "compose", "-p", "offline-check"]
        for file in files:
            args.extend(["-f", file])
        return json.loads(subprocess.check_output([*args, "config", "--format", "json"], cwd=root, env=values))

    test = {"State.Running":True, "NetworkSettings.Networks":{"private-proxy":{"IPAddress":"172.22.0.2"}},
            "Mounts":[{"Destination":"/bridge","Source":str(lab/"bridge")},
                      {"Destination":"/run/secrets/paltools","Source":str(key),"RW":False}]}
    settings = dict(TRAEFIK_ENTRYPOINTS_WEBSECURE_ADDRESS=":443", PALTOOLS_TRIAL="true", PALTOOLS_BRIDGE="/bridge", PUID=str(uid), PGID=str(gid),
                    PALWORLD_PALLADIUM_ADMINS="A"*32)
    def fake_run(*args):
        if args[0] == "netbird":
            return json.dumps({"management":{"connected":True}, "netbirdIp":host+"/16"})
        return f"1: wt0 inet {host}/16" if args[0]=="ip" else "bridge"

    with patch.object(d, "inspect", lambda _,key: test[key]), patch.object(d, "setting", lambda _,key: settings.get(key, "")), \
            patch.object(d, "run", fake_run), \
            patch.object(d, "management", lambda _,cfg: d.verify_policy(cfg, peers, groups, policies(rule))):
        write()
        for ip in ("0.0.0.0", "192.168.1.2", other, "::"):
            test["NetworkSettings.Ports"] = {"443/tcp":[{"HostIp":ip,"HostPort":"443"}]}
            denied(d.preflight, lab, private)
        test["NetworkSettings.Ports"] = {"443/tcp":[{"HostIp":host,"HostPort":"443"}]}
        for optional in (False, True):
            if optional:
                write(PALTOOLS_AUTH_MODE="authentik", PALTOOLS_AUTHENTIK_UID="owner",
                      PALTOOLS_AUTHENTIK_MIDDLEWARE="private-auth@file")
            cfg = d.preflight(lab,private)
            env = dict(common, TRIAL_LAB=str(lab), TRIAL_PRIVATE=str(private), **cfg)
            model = render([deploy / "dashboard.compose"], env)
            assert list(model["services"]) == ["api"]
            api = model["services"]["api"]
            assert not api.get("ports") and model["networks"]["private_proxy"]["external"]
            assert api["read_only"] and api["cap_drop"] == ["ALL"]
            assert not any("docker.sock" in v["source"] or v["target"] == "/palworld" for v in api["volumes"])
            labels = api["labels"]
            assert labels["traefik.http.middlewares.paltools-owner.ipallowlist.sourcerange"] == owner + "/32"
            prefix = "traefik.http.routers.paltools."
            assert labels[prefix+"tls"] == "true" and labels[prefix+"entrypoints"] == "websecure"
            assert labels[prefix+"middlewares"] == "paltools-owner,paltools-strip" + (",private-auth@file" if optional else "")

    shutil.copy(module / "app.yaml", root)
    shutil.copy(module / ".env.example", root / ".env")
    (root / "config").mkdir()
    game = render(["app.yaml", module / "overrides/trial.yaml", deploy / "bridge.compose"],
                  dict(common, PALWORLD_PASSWORD="dummy", PALWORLD_ADMIN_PASSWORD="dummy-admin",
                       PALWORLD_MODE="paltools", PALWORLD_TRIAL_NETWORK="original",
                       PALWORLD_TRIAL_VOLUME="test", PALWORLD_TRIAL_PATH=str(lab / "server"),
                       PALTOOLS_BRIDGE_KEY=str(key), PALTOOLS_MAILBOX=str(lab / "bridge")))["services"]["palworld"]
    assert game["environment"]["PALTOOLS_BRIDGE"] == "/bridge"
    mounts = {v["target"]:v for v in game["volumes"]}
    assert mounts["/run/secrets/paltools"]["read_only"] and mounts["/bridge"]["source"] == str(lab / "bridge")
    assert mounts["/palworld"]["source"] == "palworld-trial" and not game.get("ports")
    print("Owner policy, private Traefik, optional Authentik and isolated trial mounts passed")
