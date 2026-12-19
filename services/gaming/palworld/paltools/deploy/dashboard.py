"""Host-only preflight for the existing private Debian Traefik and NetBird policy."""
import argparse
from http.client import HTTPSConnection
import ipaddress
import json
import os
from pathlib import Path
import re
import subprocess
import secrets

HERE = Path(__file__).resolve().parent
PROJECT = "bunyx-paltools-trial"
DYNAMIC = Path("/opt/projects/traefik-private/dynamic")
NET = ipaddress.IPv4Network("100.64.0.0/10")


def require(ok, message):
    if not ok:
        raise ValueError(message)


def address(value):
    return ipaddress.IPv4Address(value)


def read_settings(private):
    cfg = {}
    for line in (private / "dashboard.env").read_text().splitlines():
        if not line.strip() or line.startswith("#"):
            continue
        key, sep, value = line.partition("=")
        require(sep and key not in cfg, "Invalid or duplicate setting")
        cfg[key] = value
    require(cfg["NETBIRD_POLICY_MODE"] in ("manual", "api"), "Choose manual or api policy verification")
    hosts = ["PALTOOLS_NAME"]
    if cfg["NETBIRD_POLICY_MODE"] == "api":
        hosts.append("NETBIRD_MANAGEMENT_HOST")
    for key in hosts:
        require(re.fullmatch(r"[a-z0-9-]+(?:[.][a-z0-9-]+)+", cfg[key]), "Check private DNS and management host")
    for key in ("TRAEFIK_CONTAINER", "TRAEFIK_ENTRYPOINT", "PALTOOLS_NETBIRD_INTERFACE"):
        require(re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]*", cfg[key]), "Missing or invalid " + key)
    require(re.fullmatch("[A-Za-z0-9_-]*", cfg["TRAEFIK_CERT_RESOLVER"]), "Invalid ACME resolver")
    host = address(cfg["PALTOOLS_NETBIRD_IP"])
    owners = {address(ip) for ip in cfg["PALTOOLS_OWNER_PEERS"].split(",")}
    require(host in NET and host not in owners and owners and all(p in NET for p in owners),
            "Require distinct NetBird peer addresses")
    cfg["OWNER_RANGES"] = ",".join(f"{p}/32" for p in sorted(owners))
    mode = cfg["PALTOOLS_AUTH_MODE"]
    uid = cfg.get("PALTOOLS_AUTHENTIK_UID", "")
    middleware = cfg.get("PALTOOLS_AUTHENTIK_MIDDLEWARE", "")
    if mode == "authentik":
        require(re.fullmatch(r"[A-Za-z0-9_.-]{1,128}", uid)
                and re.fullmatch(r"[A-Za-z0-9_.-]+@(file|docker)", middleware),
                "Require Authentik owner UID and existing forward-auth middleware")
    else:
        require(mode == "trusted" and not uid and not middleware, "Check explicit dashboard authentication mode")

    return cfg


def verify_policy(cfg, peers, groups, policies):
    """Require explicit owner-only access and reject overlapping broader grants."""
    host = cfg["PALTOOLS_NETBIRD_IP"]
    want = set(cfg["PALTOOLS_OWNER_PEERS"].split(","))
    by_id = {p["id"]: p["ip"] for p in peers}
    require(len(set(by_id.values())) == len(peers) and {host, *want} <= set(by_id.values()), "Missing or duplicate peers")
    members = {g["id"]: {by_id[p["id"]] for p in g["peers"]} for g in groups}
    def expand(refs):
        return set().union(*(members[g["id"]] for g in refs))
    permit = set()
    for policy in policies:
        if not policy["enabled"]:
            continue
        for rule in policy["rules"]:
            if not rule["enabled"] or rule["action"] != "accept" or rule["protocol"] not in ("all", "tcp"):
                continue
            ports, ranges = rule.get("ports") or [], rule.get("port_ranges") or []
            if rule["protocol"] == "tcp" and (ports or ranges) and "443" not in ports and not any(
                    r["start"] <= 443 <= r["end"] for r in ranges):
                continue
            sources, destinations = expand(rule.get("sources", [])), expand(rule.get("destinations", []))
            directions = [(sources, destinations)]
            if rule["bidirectional"]:
                directions.append((destinations, sources))
            for src, dst in directions:
                if host in dst:
                    require(src and src <= want, "Broader or unsupported policy grants access to BUNYX-01 HTTPS")
                    if rule["protocol"] == "tcp" and ports == ["443"] and not ranges:
                        permit.update(src)
    require(permit == want, "Missing enabled owner-only NetBird TCP 443 policy")


def management(private, cfg):
    path = private / "netbird.token"
    require(not path.is_symlink() and path.stat().st_uid == os.geteuid() and path.stat().st_mode & 0o077 == 0,
            "Protect the host-only policy reader token")
    token = path.read_text().strip()
    require(re.fullmatch(r"[A-Za-z0-9_.-]+", token), "Invalid NetBird reader token")
    def get(resource):
        conn = HTTPSConnection(cfg["NETBIRD_MANAGEMENT_HOST"], timeout=10)
        try:
            conn.request("GET", "/api/" + resource, headers={"Authorization": "Token " + token})
            reply = conn.getresponse()
            require(reply.status == 200, "Cannot verify NetBird " + resource)
            rows = json.loads(reply.read())
            require(isinstance(rows, list), "Unsupported NetBird response")
            return rows
        finally:
            conn.close()
    verify_policy(cfg, get("peers"), get("groups"), get("policies"))


def run(*args):
    return subprocess.check_output(args, text=True).strip()


def inspect(container, field):
    return json.loads(run("docker", "inspect", "-f", "{{json ." + field + "}}", container))


def setting(container, name):
    template = '{{range .Config.Env}}{{if eq (index (split . "=") 0) "' + name + '"}}{{println .}}{{end}}{{end}}'
    return run("docker", "inspect", "-f", template, container).removeprefix(name + "=")


def check_access(private):
    require(private.is_dir() and private.stat().st_uid == os.geteuid() and private.stat().st_mode & 0o777 == 0o700,
            "Require a private directory owned by the operator")
    cfg = read_settings(private)
    ip = cfg["PALTOOLS_NETBIRD_IP"]
    status = json.loads(run("netbird", "status", "--json"))
    require(status["management"]["connected"] is True and status["netbirdIp"].split("/")[0] == ip,
            "NetBird management disconnected or local peer address mismatch")
    device = cfg["PALTOOLS_NETBIRD_INTERFACE"]
    require(" inet " + ip + "/" in run("ip", "-o", "-4", "addr", "show", "dev", device), "NetBird address absent")
    proxy = cfg["TRAEFIK_CONTAINER"]
    require(inspect(proxy, "State.Running") and inspect(proxy, "HostConfig.NetworkMode") == "host",
            "Require the existing running host-networked private Traefik")
    require(any(Path(m.get("Source", "")) in (DYNAMIC, DYNAMIC.parent) for m in inspect(proxy, "Mounts")),
            "Expected private file provider directory mount")
    pids = set(run("docker", "top", proxy, "-eo", "pid").split()[1:])
    sockets = run("ss", "-H", "-ltnp", "sport = :443").splitlines()
    bound = {row.split()[3] for row in sockets if pids.intersection(re.findall(r"pid=(\d+)", row))}
    require(bound == {ip + ":443"}, "Cannot verify exclusive private Traefik listener. Check ss process visibility")
    if cfg["NETBIRD_POLICY_MODE"] == "api":
        management(private, cfg)
    return cfg


def route(cfg, secret):
    doc = json.loads((HERE / "paltools.yml.example").read_text())
    http = doc["http"]
    backend = http["services"]["paltools"]["loadBalancer"]["servers"][0]
    backend["url"] = backend["url"].replace("localhost", "127.0.0.1")
    router = http["routers"]["paltools"]
    router["entryPoints"] = [cfg["TRAEFIK_ENTRYPOINT"]]
    router["rule"] = "Host(`" + cfg["PALTOOLS_NAME"] + "`)"
    if cfg["TRAEFIK_CERT_RESOLVER"]:
        router["tls"]["certResolver"] = cfg["TRAEFIK_CERT_RESOLVER"]
    if cfg["PALTOOLS_AUTH_MODE"] == "authentik":
        router["middlewares"].insert(-1, cfg["PALTOOLS_AUTHENTIK_MIDDLEWARE"])
    middle = http["middlewares"]
    middle["paltools-owner"]["ipAllowList"]["sourceRange"] = cfg["OWNER_RANGES"].split(",")
    middle["paltools-backend"]["headers"]["customRequestHeaders"]["X-PalTools-Proxy"] = secret
    return json.dumps(doc, indent=2) + "\n"


def approve(cfg, boundary):
    print("Owner devices for", cfg["PALTOOLS_NAME"], cfg["PALTOOLS_OWNER_PEERS"])
    if cfg["NETBIRD_POLICY_MODE"] == "manual":
        require(input("After checking owner-only NetBird TCP 443 policy, firewall and private Traefik, "
                      "type OWNER POLICY VERIFIED: ") == "OWNER POLICY VERIFIED", "Missing manual owner approval")
    if boundary:
        require(input("After live owner, denied peer, LAN, public and direct backend checks, "
                      "type LIVE BOUNDARIES PASSED: ") == "LIVE BOUNDARIES PASSED", "Boundary tests required")


def preflight(lab, private):
    require(lab.is_dir() and lab.stat().st_uid == os.geteuid() and lab.stat().st_mode & 0o777 == 0o700,
            "Require a private trial directory")
    cfg = check_access(private)
    game = "palworld-trial"
    require(inspect(game, "State.Running") and setting(game, "PALTOOLS_TRIAL") == "true"
            and setting(game, "PALTOOLS_BRIDGE") == "/bridge", "Require dashboard-enabled trial")
    mounts = {v["Destination"]: v for v in inspect(game, "Mounts")}
    require(mounts["/bridge"]["Source"] == str(lab / "bridge")
            and mounts["/run/secrets/paltools"]["Source"] == str(lab / "bridge.key")
            and not mounts["/run/secrets/paltools"]["RW"], "Trial mailbox or key mismatch")
    uid, gid = int(setting(game, "PUID")), int(setting(game, "PGID"))
    owner = setting(game, "PALWORLD_PALLADIUM_ADMINS")
    require(uid > 0 and gid > 0 and re.fullmatch("[0-9a-fA-F]{32}", owner) and int(owner, 16),
            "Require nonroot game IDs and exactly one owner")
    require((private / "art").is_dir() and not (private / "art").is_symlink(), "Create private art directory")
    state = lab / "state"
    if not state.exists():
        state.mkdir(mode=0o700)
        os.chown(state, uid, gid)
    for path in (lab / "bridge", state, lab / "bridge.key"):
        stat = path.lstat()
        require(not path.is_symlink() and (stat.st_uid, stat.st_gid) == (uid, gid)
                and stat.st_mode & 0o777 == (0o400 if path.name == "bridge.key" else 0o700), "Unsafe trial permissions")
    cfg.update(TRIAL_UID=str(uid), TRIAL_GID=str(gid), TRIAL_OWNER=owner)
    return cfg


def verify_route(cfg, lab):
    key = lab / "proxy.key"
    secret = key.read_text().strip()
    require(not key.is_symlink() and key.stat().st_mode & 0o777 == 0o400
            and re.fullmatch("[a-f0-9]{64}", secret), "Unsafe proxy credential")
    installed = DYNAMIC / "paltools.yml"
    require(not installed.is_symlink() and installed.stat().st_mode & 0o037 == 0
            and installed.read_text() == route(cfg, secret), "Check installed route content and permissions")


def main():
    import sys
    if len(sys.argv) == 3 and sys.argv[1] == "access":
        cfg = check_access(Path(sys.argv[2]).resolve())
        require(not run("ss", "-H", "-ltn", "sport = :18765") and not (DYNAMIC / "paltools.yml").exists(),
                "Backend port or route already in use")
        print("Private listener verified. Policy mode:", cfg["NETBIRD_POLICY_MODE"],
              "(manual requires owner approval before launch)")
        return
    parser = argparse.ArgumentParser()
    parser.add_argument("command", choices=("up", "check", "enable", "down"))
    parser.add_argument("lab", type=Path)
    parser.add_argument("private", type=Path)
    args = parser.parse_args()
    lab, private = args.lab.resolve(), args.private.resolve()
    require(re.fullmatch("palworld-test-[A-Za-z0-9]+", lab.name) and ":" not in str(lab) + str(private),
            "Use isolated trial directories")
    values = dict(PALTOOLS_NAME="offline.example.com", PALTOOLS_OWNER_PEERS="127.0.0.1",
                  PALTOOLS_AUTH_MODE="offline", PALTOOLS_AUTHENTIK_UID="",
                  TRIAL_UID="65532", TRIAL_GID="65532", TRIAL_OWNER="offline")
    if args.command != "down":
        cfg = preflight(lab, private)
        values = {k: cfg[k] for k in values}
    env = {k: os.environ[k] for k in ("PATH", "HOME", "DOCKER_CONFIG") if k in os.environ}
    env.update(values, TRIAL_LAB=str(lab), TRIAL_PRIVATE=str(private))
    def compose(*cmd):
        return subprocess.check_output(["docker", "compose", "--env-file", "/dev/null", "-p", PROJECT,
                        "-f", HERE / "dashboard.compose", *cmd], env=env, text=True).strip()
    if args.command == "down":
        compose("down")
        return
    compose("config", "--quiet")
    if args.command == "check":
        return
    installed = DYNAMIC / "paltools.yml"
    if args.command == "up":
        require(not installed.exists() and not installed.is_symlink() and not compose("ps", "-aq")
                and not run("ss", "-H", "-ltn", "sport = :18765"), "Existing route, dashboard or busy backend port")
        approve(cfg, False)
        secret = secrets.token_hex(32)
        key = lab / "proxy.key"
        with key.open("x") as stream:
            os.fchmod(stream.fileno(), 0o400)
            os.fchown(stream.fileno(), int(cfg["TRIAL_UID"]), int(cfg["TRIAL_GID"]))
            stream.write(secret + "\n")
        with (lab / "paltools.yml").open("x") as stream:
            os.fchmod(stream.fileno(), 0o600)
            stream.write(route(cfg, secret))
        compose("up", "-d", "--build")
        print("Boundary test mode only. Install the private staged paltools.yml and test before enabling.")
    else:
        api = compose("ps", "-q", "api")
        require(api and inspect(api, "HostConfig.NetworkMode") == "host"
                and any(v["Destination"] == "/run/secrets/proxy" and v["Source"] == str(lab / "proxy.key")
                        and not v["RW"] for v in inspect(api, "Mounts"))
                and all(setting(api, k) == v for k, v in {
                    "PALTOOLS_HOST": values["PALTOOLS_NAME"], "PALTOOLS_OWNER_PEERS": values["PALTOOLS_OWNER_PEERS"],
                    "PALTOOLS_AUTH_MODE": values["PALTOOLS_AUTH_MODE"], "PALTOOLS_AUTHENTIK_UID": values["PALTOOLS_AUTHENTIK_UID"],
                    "PALWORLD_PALLADIUM_ADMINS": values["TRIAL_OWNER"]}.items()), "Dashboard mismatch")
        listener = run("ss", "-H", "-ltnp", "sport = :18765").splitlines()
        require(len(listener) == 1 and listener[0].split()[3] == "127.0.0.1:18765"
                and str(inspect(api, "State.Pid")) in re.findall(r"pid=(\d+)", listener[0]),
                "Expected dashboard process on loopback only")
        verify_route(cfg, lab)
        approve(cfg, True)
        code = input("Enter the code returned by the owner HTTPS boundary probe: ")
        require(re.fullmatch("[0-9a-f]{24}", code), "Invalid boundary code")
        subprocess.run(["docker", "exec", "-i", api, "sh", "-c", "umask 077 && cat > /tmp/boundary-approved"],
                       input=code, text=True, check=True)
        print("Confirm the owner sees the dashboard. A wrong code leaves the probe in place.")


if __name__ == "__main__":
    try:
        main()
    except ValueError as exc:
        raise SystemExit(f"Private dashboard unavailable. {exc}") from None
    except (EOFError, OSError, KeyError, TypeError, subprocess.CalledProcessError):
        raise SystemExit("Private dashboard preflight failed. Check settings, bindings, policy and trial identity.") from None
