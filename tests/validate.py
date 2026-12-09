"""Check the repository's deployment models without a Docker daemon."""
import ipaddress
import itertools
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
from urllib.parse import urlsplit

import yaml

ROOT = Path(__file__).resolve().parents[1]
MATRIX = json.loads((ROOT / "tests/fixtures/deployments.json").read_text())
REQUIRED = re.compile(r"\$\{(\w+):\?")
PROJECT = "bunyx-validation"
ARR = {"bazarr", "flaresolverr", "lidarr", "prowlarr", "radarr", "seerr", "sonarr"}
SOCKET = "/var/run/docker.sock"
EXPECTED_PORTS = {
    "qbittorrent": (8080, 8080), "romm": (8085, 8080),
    "vaultwarden": (8086, 80), "mealie": (9925, 9000),
    "authentik-server": (9000, 9000), "firefox": (5800, 5800),
    "arcane": (3552, 3552),
}
SAFE_ENV = {
    key: os.environ[key] for key in ("PATH", "HOME", "DOCKER_CONFIG", "DOCKER_HOST")
    if key in os.environ
}


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def parse_env(text):
    return dict(re.findall(r"^([A-Za-z_]\w*)=(.*)$", text, re.M))


def compose(cwd, files, missing=None):
    args = ["docker", "compose", "-p", PROJECT]
    for file in files:
        args.extend(("-f", str(file)))
    result = subprocess.run(
        [*args, "config", "--format", "json"], cwd=cwd, env=SAFE_ENV,
        capture_output=True, text=True,
    )
    if missing:
        require(result.returncode and missing in result.stderr,
                f"{files}: expected failure for missing {missing}")
        return None
    require(result.returncode == 0, f"{files}: {result.stderr.strip()}")
    require("variable is not set" not in result.stderr, result.stderr.strip())
    return json.loads(result.stdout)


def bind_overlaps(a, b):
    if not a or not b:
        return True
    ip_a, ip_b = ipaddress.ip_address(a), ipaddress.ip_address(b)
    return ip_a.version == ip_b.version and (
        ip_a == ip_b or ip_a.is_unspecified or ip_b.is_unspecified
    )


def published(model):
    result = []
    for name, svc in model["services"].items():
        for port in svc.get("ports", []):
            first, _, last = str(port["published"]).partition("-")
            result.append((name, port["protocol"], port.get("host_ip"),
                           int(first), int(last or first), int(port["target"])))
    return result


def port_conflicts(model, label):
    for a, b in itertools.combinations(published(model), 2):
        if a[1] == b[1] and a[3] <= b[4] and b[3] <= a[4] and bind_overlaps(a[2], b[2]):
            raise AssertionError(f"{label}: overlapping published ports: {a} and {b}")


def networks(model, service):
    return {model["networks"][key]["name"]
            for key in model["services"][service].get("networks", {})}


def has_socket(service):
    return any(v.get("source") == SOCKET for v in service.get("volumes", []))


def check_proxy(model, name, svc, bases):
    labels = svc.get("labels", {})
    proxy = labels.get("traefik.docker.network")
    if not proxy:
        return
    attached = networks(model, name)
    require(proxy in attached, f"{name}: Traefik backend lacks {proxy}")
    base = bases[name]
    backends = {
        key.split(".")[3]: int(value) for key, value in labels.items()
        if key.endswith(".loadbalancer.server.port")
    }
    base_ports = {p["target"] for p in base.get("ports", [])}
    if name == "gluetun":
        base_ports = {5800, 8080}
    if name == "calibre":
        # LinuxServer exposes the same WebUI over HTTP and HTTPS.
        base_ports.add(8080)
    for backend, target in backends.items():
        require(target in base_ports, f"{name}: invalid proxy backend port {target}")
        require(target not in {p["target"] for p in svc.get("ports", [])},
                f"{name}: proxied listener still published")
        if backend == "firefox":
            prefix = "traefik.http.services.firefox.loadbalancer"
            require(labels[prefix + ".server.scheme"] == "https" and
                    labels[prefix + ".serverstransport"].endswith("@file"),
                    f"{name}: Firefox backend TLS incomplete")
    if name in ARR:
        require(attached == {"arr-proxy"}, f"{name}: expected only arr-proxy")
    if name == "homeassistant" and len(attached) == 2:
        require(attached == {proxy, "homeassistant"}, "Home Assistant combined networks")
    else:
        retained = {PROJECT + "_" + n for n in base.get("networks", {})} if base.get("depends_on") else set()
        require(attached == {proxy, *retained}, f"{name}: unexpected proxy networks {attached}")


def check_model(model, label, bases):
    require(model.get("services"), f"{label}: empty deployment")
    port_conflicts(model, label)
    for name, svc in model["services"].items():
        env = svc.get("environment", {})
        if svc.get("network_mode", "").startswith("container:"):
            require(name in {"firefox", "qbittorrent"} and
                    svc["network_mode"] == "container:gluetun" and
                    not svc.get("networks") and not svc.get("ports"),
                    f"{name}: VPN namespace or attachments incorrect")
        if name in {"arcane-postgres", "authentik-postgresql", "jellystat-db", "romm-db"}:
            require(not svc.get("ports") and len(svc["networks"]) == 1 and
                    all(not model["networks"][n].get("external") for n in svc["networks"]),
                    f"{name}: database exposure")
        if name == "firefox":
            expected = {"SECURE_CONNECTION": "1", "WEB_AUTHENTICATION": "1",
                        "WEB_AUTHENTICATION_ALLOW_INSECURE": "0", "WEB_LISTENING_PORT": "5800",
                        "VNC_LISTENING_PORT": "-1"}
            require(all(env.get(k) == v for k, v in expected.items()) and
                    all(env.get("WEB_AUTHENTICATION_" + k) for k in ("USERNAME", "PASSWORD")),
                    "Firefox authentication, TLS or listeners changed")
        if name == "qbittorrent":
            require(env.get("WEBUI_PORT") == "8080", "qBittorrent listener must stay at 8080")
        if name == "gluetun":
            require(env.get("FIREWALL") == "on" and
                    "arr-proxy" not in networks(model, name) and
                    {p["target"] for p in svc.get("ports", [])} <= {5800, 8080},
                    "Gluetun firewall, routing or publication unsafe")
        check_proxy(model, name, svc, bases)


def check_dynamic(root):
    folder = root / "services/networking"
    for name, port, scheme in (("qbittorrent", 8080, "http"), ("firefox", 5800, "https")):
        data = yaml.safe_load((folder / f"gluetun/config/traefik/{name}.yaml.example").read_text())["http"]
        router = data["routers"][name]
        backend = data["services"][router["service"]]["loadBalancer"]
        url = urlsplit(backend["servers"][0]["url"])
        require((url.scheme, url.hostname, url.port) == (scheme, "192.168.100.10", port)
                and router["tls"] == {}, f"{name}: invalid VLAN routing sample")
        if name == "firefox":
            transports = yaml.safe_load(
                (folder / "traefik/config/firefox-backend.yaml.example").read_text()
            )["http"]["serversTransports"]
            transport = transports[backend["serversTransport"]]
            require(transport.get("rootCAs") and not transport.get("insecureSkipVerify"),
                    "Firefox backend must verify its certificate")


def check_repository(root):
    subprocess.run(["git", "init", "-q", root], check=True)
    base = "services/media/new-app/"
    visible = [base + name for name in ("new-app.yaml", ".env.example",
              "overrides/traefik.yaml", "config/static.yaml.example")]
    hidden = [base + name for name in (".env", "data/db.sqlite", "media/example.mkv",
             "config/private.key", "config/private.pem", "secrets/token.txt")]
    hidden += ["services/automation/mosquitto/config/passwd", base + "config/acme.json"]
    for path in visible + hidden:
        status = subprocess.run(["git", "check-ignore", "--no-index", "--quiet", path],
                                cwd=root).returncode
        require(status == int(path in visible), f"unexpected gitignore result for {path}")

    forbidden = re.compile(
        r"-----BEGIN [A-Z ]*PRIVATE KEY-----|(?:ghp_|github_pat_|xox[baprs]-)[\w-]{16,}"
        r"|\bAKIA[A-Z0-9]{16}\b|/home/[^\s/]+/|/Users/[^\s/]+/"
    )
    candidates = (root / "services").rglob("*")
    for path in itertools.chain(candidates, (root / "compose.yaml", root / "README.md")):
        if not path.is_file():
            continue
        require(path.name != ".env" and "data" not in path.relative_to(root).parts,
                f"private runtime file {path}")
        content = path.read_text()
        require(not forbidden.search(content), f"possible private data in {path}")
        if path.name == "README.md":
            continue
        for url in re.findall(r"https?://[a-zA-Z0-9][^\s`\"')]+", content):
            host = urlsplit(url).hostname
            require(host in {"localhost", "192.168.100.10", "getarcane.app"}
                    or (host and host.endswith(".example.com")),
                    f"{path}: use a generic service URL in examples")
        if path.name == ".env.example":
            for key, value in parse_env(content).items():
                if re.search(r"(?:PASSWORD|PASSWD|_PASS|SECRET|ENCRYPTION_KEY|PRIVATE_KEY|API_KEY|TOKEN)$", key):
                    require(not value, f"{path}: credential example {key} must be empty")
    return len(visible + hidden)


def main():
    subprocess.run(["docker", "compose", "version"], check=True)
    counts = dict.fromkeys(("base", "override", "combined", "include", "missing", "custom-port"), 0)
    with tempfile.TemporaryDirectory(prefix="bunyx-validation-") as temporary:
        root = Path(temporary)
        tracked = subprocess.check_output(["git", "ls-files", "-z", "services"], cwd=ROOT)
        for file in tracked.decode().split("\0"):
            if file:
                path = root / file
                path.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(ROOT / file, path)
        for name in ("compose.yaml", ".gitignore", "README.md"):
            shutil.copyfile(ROOT / name, root / name)
        ignore_count = check_repository(root)
        check_dynamic(root)
        apps = {p.parent.name: p.parent for p in sorted(root.glob("services/*/*/.env.example"))}
        discovered = {p.parent for p in root.glob("services/*/*/*.yaml")}
        require(discovered == set(apps.values()), "base Compose files and templates differ")
        overrides = {app: sorted(p.stem for p in path.glob("overrides/*.yaml"))
                     for app, path in apps.items()}
        envs = {}
        for app, path in apps.items():
            template = path / ".env.example"
            values = parse_env(template.read_text())
            comments = parse_env(re.sub(r"^# ", "", template.read_text(), flags=re.M))
            required = {k for file in path.rglob("*.yaml") for k in REQUIRED.findall(file.read_text())}
            require(required <= comments.keys(), f"{app}: undocumented required variables {required - comments.keys()}")
            for k in required:
                values[k] = values.get(k) or comments[k] or "synthetic-validation-only"
            if app == "gluetun":
                values["FIREWALL_INPUT_PORTS"] = "8080,5800"
            # A unique value in each app catches resolution from the wrong directory.
            values["BUNYX_VALIDATION_APP"] = app
            envs[app] = values
            write_env(path, values)

        def files(app, selected):
            return [apps[app] / f"{app}.yaml",
                    *(apps[app] / "overrides" / f"{name}.yaml" for name in selected)]

        bases = {}
        for app, path in apps.items():
            model = compose(path, files(app, []))
            counts["base"] += 1
            bases.update(model["services"])
            for svc in model["services"].values():
                require(list(svc.get("networks", [])) == [app.replace("-", "_") + "_network"],
                        f"{app}: base must use its dedicated network")
            if app == "firefox":
                require(published(model)[0][2] == "127.0.0.1", "Firefox default is not loopback")
            for svc, expected in EXPECTED_PORTS.items():
                if svc in model["services"]:
                    require(any((p[3], p[5]) == expected for p in published(model)), f"{svc}: incorrect port default")
            check_model(model, app, bases)

        for app, path in apps.items():
            selections = [()] + [(override,) for override in overrides[app]]
            for selected in selections:
                selected_files = files(app, selected)
                if selected:
                    model = compose(path, selected_files)
                    counts["override"] += 1
                    check_model(model, f"{app}/{selected}", bases)
                    check_special(model, app, selected)
                remaining = set(REQUIRED.findall(selected_files[-1].read_text()))
                if selected:
                    remaining -= set(REQUIRED.findall(selected_files[0].read_text()))
                for key in sorted(remaining):
                    write_env(path, {**envs[app], key: ""})
                    compose(path, selected_files, missing=key)
                    counts["missing"] += 1
                write_env(path, envs[app])

        for app, changes, expected in (
            ("firefox", {"FIREFOX_BIND_IP": "127.0.0.2", "FIREFOX_HOST_PORT": "15800"},
             ("127.0.0.2", 15800, 5800)),
            ("qbittorrent", {"QBITTORRENT_HOST_PORT": "18080"}, (None, 18080, 8080)),
            ("gluetun", {"GLUETUN_QBITTORRENT_HOST_PORT": "18080"}, (None, 18080, 8080)),
        ):
            path = apps[app]
            write_env(path, {**envs[app], **changes})
            model = compose(path, files(app, ["qbittorrent"] if app == "gluetun" else []))
            require(any((p[2], p[3], p[5]) == expected for p in published(model)),
                    f"{app}: custom host binding changed the internal listener")
            check_model(model, f"{app} custom host binding", bases)
            write_env(path, envs[app])
            counts["custom-port"] += 1

        for app, pairs in MATRIX["compatible_pairs"].items():
            for pair in pairs:
                for order in (pair, pair[::-1]):
                    model = compose(apps[app], files(app, order))
                    counts["combined"] += 1
                    check_model(model, f"{app}/{order}", bases)
                    check_special(model, app, order)

        def include(label, selection, attach_proxy=False):
            entries = []
            for app, selected in selection.items():
                paths = [str(p.relative_to(root)) for p in files(app, selected)]
                entries.append({"path": paths} if selected else paths[0])
            master = root / "audit.yaml"
            stub = {"include": entries}
            master.write_text(json.dumps(stub))
            model = compose(root, [master])
            if attach_proxy:
                proxy_networks = {s.get("labels", {}).get("traefik.docker.network")
                                  for s in model["services"].values()} - {None}
                # Compose includes cannot merge parent and included service definitions.
                attachment = root / "audit-traefik.yaml"
                keys = {f"audit_proxy_{i}": {"external": True, "name": net}
                        for i, net in enumerate(sorted(proxy_networks))}
                attachment.write_text(json.dumps({"services": {"traefik": {"networks": list(keys)}},
                                                  "networks": keys}))
                for i, app in enumerate(selection):
                    if app == "traefik":
                        paths = entries[i]["path"] if isinstance(entries[i], dict) else [entries[i]]
                        entries[i] = {"path": [*paths, attachment.name]}
                master.write_text(json.dumps(stub))
                model = compose(root, [master])
                require(proxy_networks <= networks(model, "traefik"), f"{label}: Traefik network missing")
            for app in selection:
                require(any(s.get("environment", {}).get("BUNYX_VALIDATION_APP") == app
                            for s in model["services"].values()), f"{label}: {app} dotenv not resolved locally")
            counts["include"] += 1
            check_model(model, label, bases)
            return model

        compose(root, [root / "compose.yaml"])
        counts["include"] += 1
        include("full standalone catalog", {app: [] for app in apps})
        include("catalog with Traefik and Arr", {
            app: (["traefik"] if "traefik" in names else
                  ["network"] if app == "flaresolverr" else
                  ["socket-proxy"] if app == "traefik" else [])
            for app, names in overrides.items()
        }, attach_proxy=True)
        for selection in MATRIX["mqtt"]:
            with_proxy = selection["homeassistant"] == ["traefik-mqtt"]
            if with_proxy:
                selection = {**selection, "traefik": []}
            model = include("Home Assistant with MQTT", selection, attach_proxy=with_proxy)
            require("homeassistant" in networks(model, "homeassistant") & networks(model, "mosquitto")
                    and not model["services"]["mosquitto"].get("ports"), "MQTT network or publication incorrect")

        for mode in MATRIX["vpn_gateway_modes"]:
            selection = {"gluetun": mode, "firefox": ["gluetun"], "qbittorrent": ["gluetun"]}
            proxy = any(name.endswith("-traefik") for name in mode)
            if proxy:
                selection["traefik"] = ["socket-proxy"]
            model = include(f"VPN gateway {mode}", selection, attach_proxy=proxy)
            check_special(model, "gluetun", mode)

    print("Validation passed: " + ", ".join(f"{count} {name}" for name, count in counts.items())
          + f", {ignore_count} gitignore paths, 2 dynamic routes.")


def write_env(path, values):
    (path / ".env").write_text("".join(f"{k}={v}\n" for k, v in values.items()))


def check_special(model, app, selected):
    if app in {"homeassistant", "mosquitto", "flaresolverr"} and "network" in selected:
        require(networks(model, app) == ({"arr-proxy"} if app == "flaresolverr" else {"homeassistant"}),
                f"{app}: incorrect shared network")
        if app != "homeassistant":
            require(not model["services"][app].get("ports"), f"{app}: unwanted host publication")
    if app == "homeassistant" and "traefik-mqtt" in selected:
        require(networks(model, app) == {"homeassistant", "homeassistant-proxy"},
                "Home Assistant: missing combined networks")
    if app in {"homarr", "authentik"}:
        svc = model["services"]["authentik-worker" if app == "authentik" else app]
        require(has_socket(svc) == ("docker" in selected), f"{app}: socket opt-in incorrect")
        if app == "authentik":
            require((svc.get("user") == "root") == ("docker" in selected), "authentik worker user")
    if app == "traefik" and "socket-proxy" in selected:
        svc = model["services"]["traefik-socket-proxy"]
        traefik = model["services"]["traefik"]
        require(has_socket(svc) and not svc.get("ports") and not has_socket(traefik)
                and svc["environment"] == {"CONTAINERS": "1", "EVENTS": "1", "PING": "1",
                                            "POST": "0", "VERSION": "1"}
                and model["networks"]["traefik_socket"]["internal"]
                and traefik["environment"]["TRAEFIK_PROVIDERS_DOCKER_ENDPOINT"]
                == "tcp://traefik-socket-proxy:2375", "Traefik socket proxy isolation")
    if app == "gluetun":
        svc = model["services"][app]
        if "macvlan" in selected:
            require(networks(model, "gluetun") == {"vpn-vlan"} and
                    svc["networks"]["gluetun_macvlan"]["ipv4_address"] == "192.168.100.10",
                    "Gluetun VLAN network or address")
        expected = {p for name, p in (("firefox", 5800), ("qbittorrent", 8080))
                    if name in selected}
        require({p["target"] for p in svc.get("ports", [])} == expected, "Gluetun bridge ingress ports")


if __name__ == "__main__":
    main()
