# Private PalTools dashboard trial

**Keep working Palladium available.** Only the isolated PalTools game copy can opt in. Use [the ordinary trial](../README.md#production-baseline-and-trial-deployment) with `bash trial.sh paltools "$lab"` for chat alone. It has no dashboard mailbox. Neither the Xbox nor the public gameplay UDP routes need dashboard access.

## Before downtime

Treat these as prerequisites to check against the existing installation. The scripts do not configure the host firewall, NetBird, DNS, identity provider or Traefik.

1. Use a Linux host with a local Docker daemon, Compose 2.24.4 or later, Bash, GNU core utilities, OpenSSL and `ip`. The host itself must have a NetBird interface with its own IPv4 address in 100.64.0.0/10. An upstream UDP proxy or a peer isolated in another container's network namespace is insufficient.
2. Require an existing [NetBird access policy](https://docs.netbird.io/how-to/manage-network-access) allowing only owner devices to this peer on TCP 8443. Check for broader grants including the default allow-all policy. Require host firewall enforcement on the Docker forwarding path that permits this listener only from the NetBird interface. Docker can bypass host input filtering. Source addresses must survive forwarding. Do not relax the gateway's source check to accept Docker or LAN addresses.
3. Use private DNS only, e.g. `paltools.bunnet.cc` pointing at that peer. No public DNS record, NetBird reverse proxy, port forward or public login path. Verify the Authentik sign-in and callback destinations also stay private. This repository's Traefik template publishes 80 and 443 without a host address. It cannot establish private-only access. Both new containers disable Traefik discovery. The dedicated nginx gateway publishes one TLS listener on the validated NetBird address.
4. Require an existing Authentik [single-application forward auth provider](https://docs.goauthentik.io/add-secure-apps/providers/proxy/forward_auth/) assigned to a private outpost with external URL `https://paltools.bunnet.cc:8443` or your chosen private name and port 8443. Restrict application access to the owner. Record the exact immutable `X-Authentik-Uid` from that account, separate from the game PlayerUId. The gateway needs a private IPv4 HTTPS endpoint serving the [nginx outpost paths](https://docs.goauthentik.io/add-secure-apps/providers/proxy/server_nginx/) with the dashboard Host header, its TLS server name and a trusted CA bundle. A virtual host accepting only the Authentik Host header will fail. Do not disable certificate checks.
5. Keep the working game `.env` private. Use exactly one 32-hex `PALWORLD_PALLADIUM_ADMINS` ID and numeric nonzero `PUID` and `PGID`. The trial storage must support POSIX ownership, hard links, atomic renames and SQLite locks. Never use an exported guest share. The host operator and anyone with Docker control remain trusted.

If any prerequisite is missing, continue with chat alone. The dashboard does not need a public route.

## Prepare private files

Run from `services/gaming/palworld/` on the host as the local Unraid operator. Set `TLS_CHAIN`, `TLS_KEY` and `OUTPOST_CA` to the existing certificate chain, matching private key and outpost CA bundle paths. The dashboard certificate must match the private name and be trusted by your phone. Preserve the new private directory path separately.

```bash
set -euo pipefail
umask 077
private=$(mktemp -d /mnt/user/appdata/paltools-private-XXXXXXXX)
printf '%s\n' "$private"
cp paltools/deploy/dashboard.env.example "$private/dashboard.env"
uid=$(sed -n 's/^PUID=//p' .env)
gid=$(sed -n 's/^PGID=//p' .env)
[[ $uid =~ ^[1-9][0-9]*$ && $gid =~ ^[1-9][0-9]*$ ]]
install -o "$uid" -g "$gid" -m 400 "$TLS_CHAIN" "$private/fullchain.pem"
install -o "$uid" -g "$gid" -m 400 "$TLS_KEY" "$private/privkey.pem"
install -o "$uid" -g "$gid" -m 400 "$OUTPOST_CA" "$private/outpost-ca.pem"
install -d -o "$uid" -g "$gid" -m 700 "$private/art" "$private/art/items" "$private/art/pals"
vi "$private/dashboard.env"
```

Set all seven values in that file using plain `KEY=value` lines without quotes. Use the interface and address from `ip -o -4 addr show`, the outpost's private IP, HTTPS port and certificate DNS name, your chosen dashboard DNS name without a port, and the owner Authentik UID. Keep secrets and private files outside the repository. The read-only artwork directory may stay empty. Only install [licensed local WebP files](../catalog/README.md) readable by the configured UID.

## Start and verify

Follow the [production baseline and trial deployment](../README.md#production-baseline-and-trial-deployment) through the extraction and change to the copied module. Retain the same shell variables `lab`, `volume` and `private`. Run the following instead of the ordinary chat-only start.

```bash
bash trial.sh paltools "$lab" dashboard
docker port palworld-trial
docker stats --no-stream palworld-trial
```

Check the existing private game and optional query UDP bindings, original bridge, Xbox join, owner chat commands and trial logs. Wait for a fresh heartbeat. Then start the independent dashboard project.

```bash
test -s "$lab/bridge/status.json"
bash paltools/deploy/dashboard.sh up "$lab" "$private"
docker ps --filter label=com.docker.compose.project=bunyx-paltools-trial --format '{{.Names}} {{.Ports}}'
docker stats --no-stream $(docker ps -q --filter label=com.docker.compose.project=bunyx-paltools-trial)
```

Confirm both services remain running. The only host mapping must be the single NetBird IPv4 address on TCP 8443. API port 8080 stays internal. Combined dashboard limits are 240 MiB and half a CPU. The game retains its own 8 GiB ceiling, 4 GiB reservation and three CPU equivalents.

- From a public connection with NetBird off, a LAN-only device and an unauthorized NetBird peer, confirm no dashboard, API or login response. Test both private name and address. A DNS failure alone is insufficient. For example, use `curl --connect-timeout 4 --resolve "$name:8443:$peer" "https://$name:8443/api/status"` with the actual DNS name and peer IP. Any HTTP response from these sources fails acceptance.
- From an authorized peer in a clean browser, require Authentik login. A second identity must receive denial. Confirm a forged `X-Authentik-Uid` without authentication cannot fetch the page or status. Confirm the configured owner can load both. A request lacking the expected Origin or CSRF token must fail. Never paste cookies or tokens into logs.
- Run one low-impact grant on the disposable copy. Verify its effect in-game and check the ledger. Repeating a request ID must have no second effect. A new intentional grant must work. Check save, reconnect, Xbox play and stability with the dashboard stopped as well as running. Resolve uncertain requests against inventory before repeating.

## Boundary and rollback

nginx discards browser-supplied headers and forwards an explicit subset. Only Authentik supplies the UID. A generated per-trial key authenticates the gateway to the API. The owner check also covers static content. The game and API share only a fresh mode-700 mailbox. Access to that directory grants the ability to submit requests. Protect it as a credential. No raw Palladium bridge, saves, Docker socket, game credentials, RCON or REST listener is exposed. Keep the SQLite ledger in `$lab/state` across dashboard restarts for duplicate protection. The owner ID, gateway key, rendered nginx configuration, ledger and trial diagnostics are private. Re-run the wrapper to rotate the key and refresh the page after restart.

To stop the optional dashboard alone, wait for pending commands to settle and run the first command below. Chat remains available. A previously submitted request can still complete. To restore the original Palladium container, preserve private diagnostics and run the remaining commands as well.

```bash
bash paltools/deploy/dashboard.sh down "$lab" "$private"
docker stop -t 120 palworld-trial
docker rm palworld-trial
docker start palworld
test "$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/palworld"}}{{.Name}}{{end}}{{end}}' palworld)" = "$volume"
docker port palworld
```

If the trial never started, skip its stop and removal. Verify original world identity, Xbox join, `!help` and absence of a TCP 8443 mapping for this project. Never import trial saves, pending requests or ledger state into another world. Keep trial files private through review.

## Offline evidence

Run `python3 paltools/deploy/check.py` from the module for simulated address rejection, header configuration and real Compose rendering. Compose 2.24.4 and 2.40.3 passed. The digest-pinned nginx image passed syntax checks with disposable TLS material and no external networking. Loopback received a denial under the original source rule. A test-only loopback rule with synthetic outpost and backend responses exercised login redirection and replacement of forged identity and gateway headers. These checks did not exercise a live account, phone, NetBird policy, private TLS infrastructure, game or Xbox session.
