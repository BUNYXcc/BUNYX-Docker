# Private PalTools dashboard on BUNYX-01

**Keep the healthy Palladium trial running until maintenance is approved.** The original `palworld` stays stopped. This optional dashboard requires a fresh PalTools **copy** of the working trial. Chat and the public NetBird UDP gameplay route remain separate. No changes to Traefik's container, Compose, network, ACME store or static settings are needed. The only future routing change is a single owner-installed file. Do not run the deployment steps during review.

## Check the private listener before downtime

Use a trusted local Debian Bash session in `services/gaming/palworld` with Docker access, Python 3.9+, NetBird CLI, iproute2 and sufficient privileges for process inspection and file ownership changes. Use the same operator throughout. Inspect locally without sharing secrets.

```bash
set -euo pipefail
umask 077
dynamic=/opt/projects/traefik-private/dynamic
test -r /opt/projects/traefik-private/compose.yaml
test -d "$dynamic"
docker inspect -f '{{.HostConfig.NetworkMode}} {{.State.Running}} {{range .Mounts}}{{println .Source .Destination}}{{end}}' bunyx-traefik-private
ip -o -4 addr show dev wt0
ss -H -ltnp 'sport = :443'
ss -H -ltn 'sport = :18765'
free -h
df -h "$dynamic"
```

Expect host mode, the watched directory or its parent mounted into Traefik, `100.105.40.2/16` on wt0, Traefik on **100.105.40.2:443** and nothing on 18765. Check the installed entrypoint name and existing ACME resolver or wildcard certificate. Verify file-provider watch is enabled, no other router or middleware owns the PalTools names, and no PROXY protocol or untrusted forwarded headers can rewrite peer identity. Never restart Traefik for this procedure. Stop if any requirement fails.

- Use private DNS pointing only to 100.105.40.2. No public DNS, NAT forwarding, shared proxy, subnet router, exit peer or public route for the dashboard. Verify Debian input filtering allows the private HTTPS listener only via wt0 and blocks non-loopback traffic to 18765. A listener bound to an IP alone does not enforce the incoming interface.
- Verify owner device identities in NetBird. Allow only that device group to BUNYX-01 on TCP 443. Check all effective policies, including All-to-All, overlapping groups, ranges and reverse grants. If a broader rule exists, stop and review dependencies separately. Never change shared policy as part of this trial. Each approved device has full owner access. Stop the dashboard before policy, address or ownership changes. Checks run on demand, with no continuous drift monitoring.
- Protect Traefik configuration, administrative API, logs, Docker and the host. Keep custom headers out of logs. The private dynamic file carries a random proxy credential. Do not use shared groups, commit it or serve it as an asset. The separate game mailbox key remains private to the game and API.
- The reported 9.8 GiB available RAM and 32 GiB free disk do not guarantee room for a build, archive and extracted copy. Follow the [capacity and fallback checks](../README.md#production-baseline-and-trial-deployment) before stopping Palladium. Never start two game servers together.

## Configure private access

```bash
private="$HOME/.config/bunyx/paltools"
test ! -e "$private"
mkdir -p -m 700 "$private"
install -d -m 755 "$private/art"
install -m 600 paltools/deploy/dashboard.env.example "$private/dashboard.env"
printf 'Retain private settings directory %s\n' "$private"
```

Edit `$private/dashboard.env` with unquoted values. Replace the example hostname. Set `PALTOOLS_OWNER_PEERS` to exact owner NetBird IPv4 addresses separated by commas. Never use the host address or a subnet. Confirm `TRAEFIK_ENTRYPOINT` against local settings. Set `TRAEFIK_CERT_RESOLVER` only if the existing ACME setup needs a named resolver on this router. Leave the art directory empty or supply [licensed WebP files](../catalog/README.md).

**Manual policy verification is the default.** No management token is needed. Only the owner should enter `OWNER POLICY VERIFIED` at startup and activation after personally checking the controls above. Missing approval stops the command.

For optional automated checks set `NETBIRD_POLICY_MODE=api` and `NETBIRD_MANAGEMENT_HOST` to your trusted HTTPS management hostname without scheme or path. Use a read-only token with full visibility of peers, groups and policies. Only in this mode run the following.

```bash
read -rsp 'NetBird policy reader token: ' nb_token
printf '\n'
printf '%s\n' "$nb_token" > "$private/netbird.token"
unset nb_token
chmod 600 "$private/netbird.token"
```

The token stays on the host. API errors or missing owner-only TCP 443 policy fail closed. Both modes require a connected NetBird agent, local listener checks and live boundary tests. Run before any game downtime.

```bash
bash paltools/deploy/dashboard.sh access "$private"
```

### Optional Authentik

The default `PALTOOLS_AUTH_MODE=trusted` has no login. Leave both Authentik fields blank. For an additional identity check choose `authentik`, specify an existing private `PALTOOLS_AUTHENTIK_MIDDLEWARE` such as `private-auth@file` and the immutable owner `PALTOOLS_AUTHENTIK_UID`. Require a verified X-Authentik-Uid response from that middleware. Test with a signed-in owner and a wrong account. Client-supplied identity and proxy headers are stripped first. The backend credential is injected last. Never fall back on authentication failure.

## Start after approval on the trial copy

Follow [Palladium preservation and backup](../README.md#production-baseline-and-trial-deployment) through `cd "$lab/module"` in the same shell. Launch once using the dashboard option.

```bash
bash trial.sh paltools "$lab" dashboard
```

Complete the [post-launch checks](../README.md#launch-once), verify Xbox play and owner chat, then wait for the new heartbeat. The dashboard uses its own Compose project, 192 MiB RAM and 0.35 CPU. The game keeps 8 GiB, 4 GiB reservation, three CPUs and its original private UDP bindings and bridge.

```bash
test -s "$lab/bridge/status.json"
bash paltools/deploy/dashboard.sh check "$lab" "$private"
bash paltools/deploy/dashboard.sh up "$lab" "$private"
ss -H -ltnp 'sport = :18765'
```

Confirm **only 127.0.0.1:18765** and the API process. The API shares Debian's host network namespace with Traefik. No Docker port mapping, bridge attachment or routing labels are used. The [example](paltools.yml.example) uses JSON syntax valid in YAML. Only install the generated `$lab/paltools.yml` containing the exact /32 list, IPv4 backend and unique credential. Never install the example. The helper never writes into Traefik's directory.

### Install the single file during approved maintenance

Verify the existing Traefik process can read a root-only file or select its dedicated private group and mode 0640. Use the root-only example below from a privileged session. Stage outside the watched directory on the same filesystem and hard-link without overwriting an existing route. Wait for the file provider to reload.

```bash
stage=$(mktemp /opt/projects/traefik-private/.paltools-XXXXXXXX)
install -o root -g root -m 600 "$lab/paltools.yml" "$stage"
ln -T "$stage" "$dynamic/paltools.yml"
unlink "$stage"
```

## Mandatory live boundary tests

Before activation, authorized GETs to both paths return only a boundary marker and the same one-time startup code. No dashboard, game data or action is available. Run from **each** client below, with its actual destination IP. Use the private hostname for SNI. Never bypass TLS errors or count them as a successful denial. Test the owner through private DNS as well.

```bash
read -rp 'Private dashboard hostname: ' name
read -rp 'Destination IPv4 for this test: ' dest
for path in / /api/status; do
  curl --noproxy '*' --max-time 6 --resolve "$name:443:$dest" -sS -w '\n%{http_code}\n' "https://$name$path" || true
done
curl --noproxy '*' --max-time 5 -sS -o /dev/null -w '%{http_code}\n' "http://$dest:18765/api/status" || true
```

| Source | Required result |
| --- | --- |
| Each owner device via NetBird to 100.105.40.2 | Both HTTPS probes return 200 with the same code. Direct backend fails. For Authentik use the authenticated browser and also verify wrong-user denial. |
| Unlisted NetBird peer to 100.105.40.2 | TCP 443 and 18765 unreachable. Even a 403 on 443 warrants policy review. Repeat with forged owner X-Forwarded-For. |
| Ordinary LAN client with NetBird off | Test both NetBird and LAN addresses. No PalTools route or backend. Verify firewall drops on the private address. |
| External client with NetBird off | Verify no public DNS or forwarding. Test the private address and any site-owned public ingress address. No PalTools response, login or direct backend. |

On BUNYX-01 simulate a local caller forging owner headers. Enter a configured owner address. Require 403.

```bash
name=$(sed -n 's/^PALTOOLS_NAME=//p' "$private/dashboard.env")
read -rp 'Owner NetBird IPv4: ' owner
curl --noproxy '*' -sS -o /dev/null -w '%{http_code}\n' -H "Host: $name" \
  -H 'X-Forwarded-Proto: https' -H "X-Forwarded-For: $owner" http://127.0.0.1:18765/api/status
```

Record results privately without the code. Stop on any unexpected access. The owner must attest the negative tests with `LIVE BOUNDARIES PASSED` and supply the current HTTPS code. The host cannot independently observe remote denials. A wrong code keeps the probe in place. A restart clears approval and requires repeating all tests.

```bash
bash paltools/deploy/dashboard.sh enable "$lab" "$private"
```

Verify owner dashboard and status, repeat negative tests, confirm writes without Origin or CSRF fail and replay a request ID only once on the copied world. Follow the [founder checklist](../README.md#founder-acceptance-checklist) before accepting the trial.

## Stop and roll back

From the copied module, restore `lab`, `private` and `dynamic` in a new shell if needed. Remove only the matching PalTools route, wait for reload and stop the API. If the file differs, stop the API immediately and investigate the route separately. Keep port 18765 reserved until the route is gone.

```bash
dynamic=/opt/projects/traefik-private/dynamic
if cmp -s "$lab/paltools.yml" "$dynamic/paltools.yml"; then
  unlink "$dynamic/paltools.yml"
fi
bash paltools/deploy/dashboard.sh down "$lab" "$private"
test ! -e "$dynamic/paltools.yml"
ss -H -ltn 'sport = :18765'
```

Shutdown needs no NetBird token or login. Confirm the route is gone and the port unused. Keep logs and keys private. An in-flight operation may finish. Use the [Palladium rollback](../README.md#rollback-to-the-working-deployment) to restore the preserved trial. Keep the original stopped. Use a fresh lab for a new installation.

## Evidence and references

Cloud tests used synthetic listener and policy data, the API parser and a real Traefik v3.6.2 loopback fixture with simulated source IPs. These cannot verify the live firewall, ACLs, ACME, Authentik or Xbox path. See [Traefik file provider](https://doc.traefik.io/traefik/reference/install-configuration/providers/others/file/), [IP allowlist](https://doc.traefik.io/traefik/reference/routing-configuration/http/middlewares/ipallowlist/), [NetBird policies](https://docs.netbird.io/how-to/manage-network-access) and [host networking](https://docs.docker.com/engine/network/drivers/host/).
