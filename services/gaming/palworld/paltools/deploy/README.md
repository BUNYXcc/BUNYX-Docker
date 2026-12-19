# BUNYX-01 private dashboard on Debian

**Trusted mode needs only your approved NetBird devices in the browser.** The existing private Traefik handles HTTPS on 443. PalTools adds one container on its existing Docker bridge, with no host port, second proxy, certificate files or application login. Authentik is [optional](#optional-authentik). Chat and public NetBird UDP gameplay stay independent. Keep the working Palladium container for rollback and use a fresh isolated trial.

## Check the existing site first

Run from `services/gaming/palworld` as the Debian operator with local Docker access and permission to assign files to the game UID and GID. Use one consistent account for the private files and launch commands. Use Bash, Python 3.11+, iproute2, OpenSSL, the native NetBird CLI and Docker Compose 2.24.4+. Do not change live game bindings, Docker networks or unrelated services to run these instructions.

1. In NetBird, verify a group containing only the owner's devices can reach the BUNYX-01 peer over **TCP 443**. Require an enabled dedicated accept rule. Remove no routes in this procedure. If an overlapping policy such as the default All-to-All grants other peers this access, leave the dashboard off. The [NetBird policy model](https://docs.netbird.io/how-to/manage-network-access) combines grants.
2. Use a private DNS name, for example `paltools.bunnet.cc`, pointing only to BUNYX-01's NetBird address. No public DNS, Internet proxy, public NetBird reverse proxy or port forwarding for this hostname. The existing Traefik must already have a matching trusted certificate, Docker provider and private user-defined bridge. This module does not create or edit Traefik, DNS, ACLs, TLS or firewall rules.
3. Verify the Debian Docker forwarding firewall admits this address and port only on the NetBird interface, preserving the peer source IP. Docker may bypass ordinary host input rules. The helper supports the repository's environment-configured Traefik entrypoint on container TCP 443 published only on the local NetBird IPv4 address at host port 443. A wildcard binding, shared NAT proxy, mesh exit node or remote Traefik instance does not meet this deployment contract. The repository's generic wildcard template alone is insufficient. Keep forwarded headers and PROXY protocol from untrusted sources disabled.
4. A trusted device has full owner access. Protect it and revoke lost devices promptly. Record each exact NetBird IPv4 address from the management console after verifying device ownership. Do not use a network range, exit peer, router or shared browser. Restrict Docker access and do not reuse a Traefik container address for another workload.
5. To fail closed on missing policies, the **host preflight** reads peers, groups and policies from the [NetBird management API](https://docs.netbird.io/api). Supply a read-only token with visibility of the full account policy and peer inventory, on Debian only. The browser, dashboard and game never receive this token. No Authentik credential is involved. Without a successful check the helper will not start the dashboard.

Inspect the actual names and bindings locally. Substitute the real private Traefik container and interface if different. Do not post the output.

```bash
set -euo pipefail
umask 077
ip -o -4 addr show dev wt0
netbird status
docker port traefik 443/tcp
docker inspect -f '{{range $n,$v := .NetworkSettings.Networks}}{{println $n $v.IPAddress}}{{end}}' traefik
private="$HOME/.config/bunyx/paltools"
install -d -m 700 "$private"
mkdir -p "$private/art"
cp -n paltools/deploy/dashboard.env.example "$private/dashboard.env"
read -rsp 'NetBird policy reader token: ' nb_token
printf '\n'
printf '%s\n' "$nb_token" > "$private/netbird.token"
unset nb_token
chmod 600 "$private/netbird.token" "$private/dashboard.env"
```

Edit `"$private/dashboard.env"` using plain unquoted values. Set the actual private hostname, local NetBird address, interface, owner device addresses separated by commas, and existing private Docker network. Check the Traefik container and entrypoint names against the installed configuration. Use the trusted NetBird management **hostname** only, without scheme or path. For self-hosted management, use a host with a system-trusted HTTPS certificate. Keep the default `PALTOOLS_AUTH_MODE=trusted` and leave both optional Authentik lines blank. The art directory may stay empty or contain [licensed files](../catalog/README.md) readable by the trial UID.

```bash
bash paltools/deploy/dashboard.sh access "$private"
```

The launcher checks the connected NetBird agent, exact local interface IP, existing HTTPS mapping, private bridge, source device IPs and effective group grants. It rejects missing or broad rules, including reverse grants and port ranges covering 443. Checks run on demand and again during startup. It does not continuously poll the management plane. Stop the dashboard before changing device ownership, policy, proxy IP or networking, then repeat the checks. If the site cannot satisfy these checks, continue with chat alone.

## Optional Authentik

Only if a second identity check is wanted, use an existing **private** Traefik forward-auth middleware. Set all three values below, replacing the examples. The middleware must authenticate every request, enforce owner access and supply the verified `X-Authentik-Uid` response header. Its private login and callback routing must already exist. Traefik strips client-supplied UIDs before invoking it. A missing or wrong UID is denied by the API. There is no fallback to trusted mode when Authentik fails.

```dotenv
PALTOOLS_AUTH_MODE=authentik
PALTOOLS_AUTHENTIK_MIDDLEWARE=private-owner@file
PALTOOLS_AUTHENTIK_UID=replace-with-immutable-owner-uid
```

## Start after approval on the trial copy

Follow the [baseline backup and copy steps](../README.md#production-baseline-and-trial-deployment) through `cd "$lab/module"`. Retain the printed absolute `lab` and `private` paths. Use the real nonroot Debian UID and GID in the copied configuration and exactly one owner PlayerUId. Use the following **instead of** the normal chat-only launch. The updated game trial and API must share the newly generated per-trial key. Do not reuse a trial created with commit 823441d.

```bash
bash trial.sh paltools "$lab" dashboard
docker port palworld-trial
docker stats --no-stream palworld-trial
test -s "$lab/bridge/status.json"
bash paltools/deploy/dashboard.sh check "$lab" "$private"
bash paltools/deploy/dashboard.sh up "$lab" "$private"
docker ps --filter label=com.docker.compose.project=bunyx-paltools-trial --format '{{.Names}} {{.Ports}}'
```

Wait for the game to initialize before the heartbeat check. Confirm the existing UDP bindings, Xbox connectivity and owner chat commands. Only the API should appear in the dashboard project. No port should map to the host. The API ceiling is 192 MiB and 0.35 CPU. The separate game container keeps its 8 GiB limit, 4 GiB reservation and three CPU equivalents.

## Verify access before using any grants

From each test device use the real name and NetBird IP. The explicit address tests routing independently of private DNS. Do not disable TLS verification.

```bash
read -rp 'Private dashboard DNS name: ' name
read -rp 'BUNYX-01 NetBird IPv4: ' peer
for path in / /api/status; do
  curl --noproxy '*' --connect-timeout 4 --resolve "$name:443:$peer" \
    -sS -o /dev/null -w '%{http_code}\n' "https://$name$path" || true
done
```

| Device | Expected outcome |
| --- | --- |
| Authorized owner peer | Both return 200 in trusted mode. Check the certificate and confirm no login. |
| Another NetBird peer | NetBird should drop the connection. Any HTTP response calls for checking the peer policy, even a 403. |
| Ordinary LAN client without NetBird | No route to the service. Also test the hostname against the server LAN IP. |
| Public connection without NetBird | No dashboard, API or login. Verify no public DNS or proxy route and test the private hostname against any existing public ingress address. |
| Owner device in Authentik mode | Require login. Wrong user must fail. Test a forged UID without a session. |

Stop on unexpected exposure. Also confirm direct TCP 8080 is unavailable from every client, a request without valid Origin and CSRF is denied, and one submitted ID cannot execute twice. Verify two deliberate grants with separate IDs. Check the private audit ledger, Xbox reconnect, saves and resource use.

## Stop and roll back

```bash
bash paltools/deploy/dashboard.sh down "$lab" "$private"
```

This works without NetBird or Authentik and leaves the external bridge and Traefik intact. Chat continues. A request already in flight may still finish. Use [the original container rollback](../README.md#rollback-to-the-working-deployment) to end the game trial. Never transfer the trial mailbox, keys, ledger or saves into production. Keep `$lab` and `$private` private. Revoking the management reader disables future preflights.

## Evidence

Both Compose versions and the offline API, policy and Lua checks exercise owner access and refusal cases. A real Traefik v3.6.2 loopback fixture with synthetic source addresses served the dashboard and status to the owner and returned 403 for an unlisted NetBird source, LAN and public sources despite a forged forwarding header. Owner POST without CSRF was rejected. No live BUNYX-01, NetBird, Authentik or public perimeter verification occurred. The device checks above are required before sign-off.
