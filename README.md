# BUNYX-Docker

**Simple by default. Advanced by choice.**

Hey, I’m Cassie. BUNYX-Docker is where I share the Docker Compose setups I use in my homelab and tutorials. If you’re self-hosting your first app or running a whole stack, you can start with one app and add what you need as you go.

My goal is to build a giant catalog of containers I’ve tested and make a video showing how to install each one.

Each app can run on its own. Its environment template gives you a place to set paths, ports, and credentials. Named volumes can point to folders you choose. When you want a shared stack, Compose can include the same app files in a single project. Features like Traefik, shared networks, and VPN routing are available through optional overrides where they fit. The default setups keep app networks separate.

[Browse apps](#application-catalog) · [Quick start](#quick-start) · [Deployment patterns](#deployment-patterns) · [BUNYX Guides](https://bunyx.cc/guides/)

## Application catalog

There are **25 apps across 10 categories**. Open an app’s folder for its Compose file, environment template, and any optional overrides.

| Category | Application | What it does |
| --- | --- | --- |
| Automation | [Home Assistant](services/automation/homeassistant/) | Brings smart home devices and automations together. Works with Mosquitto for MQTT. |
| Automation | [Mosquitto](services/automation/mosquitto/) | MQTT broker for devices and apps. Includes a shared-network option. |
| Backups | [Zerobyte](services/backups/zerobyte/) | Schedules and manages backups through a web interface. |
| Dashboards | [Homarr](services/dashboards/homarr/) | Homelab dashboard for apps, links, and widgets. |
| Downloads | [qBittorrent](services/downloads/qbittorrent/) | BitTorrent client with a web interface and an optional Gluetun setup. |
| Gaming | [RomM](services/gaming/romm/) | Organizes and serves a game library. Includes MariaDB. |
| Management | [Arcane](services/management/arcane/) | Manages Docker resources from a web interface. Includes PostgreSQL. |
| Media | [Jellyfin](services/media/jellyfin/) | Streams your own movies, shows, and music. |
| Media | [Jellystat](services/media/jellystat/) | Tracks Jellyfin activity and viewing stats. Includes PostgreSQL. |
| Media | [Calibre](services/media/calibre/) | Manages and converts ebooks. |
| Media | [Calibre-Web](services/media/calibre-web/) | Lets you browse and read books from a Calibre library in a browser. |
| Media | [Prowlarr](services/media/prowlarr/) | Manages indexers for Sonarr, Radarr, and other compatible apps. |
| Media | [Sonarr](services/media/sonarr/) | Organizes and automates TV downloads. |
| Media | [Radarr](services/media/radarr/) | Organizes and automates movie downloads. |
| Media | [Lidarr](services/media/lidarr/) | Organizes and automates music downloads. |
| Media | [Bazarr](services/media/bazarr/) | Finds and manages subtitles for Sonarr and Radarr libraries. |
| Media | [Seerr](services/media/seerr/) | Lets users request movies and shows. |
| Networking | [Traefik](services/networking/traefik/) | Reverse proxy that routes requests to apps by hostname. |
| Networking | [Gluetun](services/networking/gluetun/) | Runs a VPN connection that other containers can share. |
| Networking | [FlareSolverr](services/networking/flaresolverr/) | Browser-based helper for compatible indexers. |
| Networking | [Technitium DNS Server](services/networking/technitium/) | Runs a DNS server for local names and upstream lookups. |
| Productivity | [Firefox](services/productivity/firefox/) | Runs Firefox in a container with a web interface and an optional Gluetun setup. |
| Productivity | [Mealie](services/productivity/mealie/) | Keeps recipes, meal plans, and shopping lists together. |
| Security | [Vaultwarden](services/security/vaultwarden/) | Bitwarden-compatible password vault server. |
| Security | [authentik](services/security/authentik/) | Provides sign-in and access control for other apps. Includes PostgreSQL. |

## How the repo is laid out

```text
services/<category>/<application>/
├── <application>.yaml   # Base Compose file
├── .env.example         # Settings you copy to .env
├── overrides/          # Optional Compose files
├── config/             # Sample or static config, where needed
└── data/               # Local runtime data, if you choose this location
```

The base file defines the app and any dependencies it runs with. Overrides change specific parts of that setup, such as adding proxy routing. Some apps also ship files you’ll need to copy into place, such as [Mosquitto’s broker config](services/automation/mosquitto/config/mosquitto.conf). Your real `.env` and runtime data directories stay on your host and out of Git.

## Quick start

You’ll need [Docker Engine and the Docker Compose plugin](#requirements). This example runs Jellyfin. Git is optional if you download the files from the [Jellyfin folder](services/media/jellyfin/) instead.

```bash
git clone https://github.com/BUNYXcc/BUNYX-Docker.git
cd BUNYX-Docker/services/media/jellyfin
cp -n .env.example .env
```

Edit `.env`. Set `JELLYFIN_DATA_PATH` to an absolute path for Jellyfin’s data, `JELLYFIN_MEDIA_PATH` to an existing media folder, and `JELLYFIN_UID` and `JELLYFIN_GID` to the account that should access those files. Create `config` and `cache` under your data path and make sure that account can write to both. For example, if you set `JELLYFIN_DATA_PATH=/srv/jellyfin` and can write there:

```bash
mkdir -p /srv/jellyfin/{config,cache}
```

Validate the named Compose file and start the project. Open Jellyfin on the host’s configured port, which defaults to `8096`.

```bash
docker compose -p jellyfin -f jellyfin.yaml config --quiet
docker compose -p jellyfin -f jellyfin.yaml up -d
```

### Use the default Compose filename

If you prefer the standard filename, copy the same base file to `compose.yaml` and run Compose from this directory. Choose one file setup for this deployment and keep the same project name when managing it.

```bash
cp -n jellyfin.yaml compose.yaml
docker compose -p jellyfin config --quiet
docker compose -p jellyfin up -d
```

### Add the Traefik override

Set `JELLYFIN_HOST` to your hostname and make sure Traefik joins the existing external network set by `JELLYFIN_PROXY_NETWORK`. Check that DNS, the entrypoint, and the certificate resolver match your proxy. This override removes Jellyfin’s direct host port and serves it through Traefik.

```bash
docker compose -p jellyfin -f jellyfin.yaml -f overrides/traefik.yaml config --quiet
docker compose -p jellyfin -f jellyfin.yaml -f overrides/traefik.yaml up -d
```

If you chose `compose.yaml`, use it as the first `-f` file in both commands. Keep the same override selection for later updates. See the [Jellyfin guide](https://bunyx.cc/guides/self-hosting/media/jellyfin/) for the full setup.

## Modular Compose deployments

Compose’s `include` lets a master file load prepared apps into one project. The paths below are relative to a master file at the repository root. Prepare each app’s `.env` and storage first. Compose resolves relative paths within each included app from that app’s directory.

Use a short entry for an app running from its base file:

```yaml
include:
  - services/productivity/mealie/mealie.yaml
```

Use a list under `path` for an app with overrides. Put the base first, then add only the overrides you need in the order the setup calls for:

```yaml
include:
  - path:
      - services/media/jellyfin/jellyfin.yaml
      - services/media/jellyfin/overrides/traefik.yaml
```

Combine those entries in one master file. This example assumes Jellyfin’s proxy is already set up on the external network.

```yaml
name: bunyx
include:
  - services/productivity/mealie/mealie.yaml
  - path:
      - services/media/jellyfin/jellyfin.yaml
      - services/media/jellyfin/overrides/traefik.yaml
```

Check for duplicate host ports, then run `docker compose config --quiet` and `docker compose config --services` from the master directory. Start the combined project there with `docker compose up -d`. Include each app once. If an app already runs on its own, plan its move into the master project so two deployments never use the same data. See the [demo Compose file](compose.yaml) and the [modular Compose guide](https://bunyx.cc/guides/docker/compose/master-compose/).

## Networking and override combinations

Start with the application’s base YAML. Select the override files below for the intended mode. With a master Compose file, put the base and selected overrides together under the same include entry.

- Standalone apps use dedicated bridge networks. Single-container proxy deployments normally replace that bridge. Apps with private dependencies retain their private bridge, and only the proxied service joins the external proxy network.
- Traefik must join each Docker network named by the app’s `traefik.docker.network` label. Adapt [Traefik’s network override](services/networking/traefik/overrides/network.yaml) to the existing external networks you serve. Combine it with `socket-proxy.yaml` in either order if you use the restricted socket proxy.
- Prowlarr, Sonarr, Radarr, Lidarr, Bazarr and Seerr use `arr-proxy` with their Traefik overrides. FlareSolverr uses its `network.yaml` on `arr-proxy`, with its host port removed. These apps keep normal Internet access.

| Application or integration | Select these overrides |
| --- | --- |
| Home Assistant standalone | Base only. Uses `homeassistant_network`. |
| Home Assistant with Traefik | `traefik.yaml` only. Uses `homeassistant-proxy`. |
| Home Assistant with MQTT | `network.yaml` only. Uses the external `homeassistant` network. |
| Home Assistant with Traefik and MQTT | `traefik-mqtt.yaml` only. Uses `homeassistant-proxy` and `homeassistant`. |
| Mosquitto on the MQTT network | `network.yaml` removes host publication. Home Assistant reaches `mosquitto:1883`. Both apps must use the same actual external network name. |
| Homarr or authentik with Docker integration | `docker.yaml` with the base, or with `traefik.yaml` in either order. |
| Firefox or qBittorrent with its own Traefik route | The app’s `traefik.yaml` only, without the VPN override. |
| Firefox or qBittorrent through Gluetun | The app’s `gluetun.yaml` only. Select the gateway mode in Gluetun’s own project. |

For either proxied Home Assistant mode, enable `http.use_x_forwarded_for` in Home Assistant’s `configuration.yaml` and add the immediate Traefik proxy to `http.trusted_proxies`. Use Traefik’s stable address on the dedicated proxy network, or the narrowly scoped subnet of that network if addresses are assigned dynamically. Restart Home Assistant after editing its configuration. [Home Assistant HTTP configuration](https://www.home-assistant.io/integrations/http/#reverse-proxies)

### Firefox remote access

Firefox requires a web username and password in every mode. Set `WEB_AUTHENTICATION_USERNAME` and `WEB_AUTHENTICATION_PASSWORD` in its local `.env`. Firefox serves HTTPS on container port `5800`, with direct VNC disabled. Standalone access defaults to `https://127.0.0.1:5800`. Change `FIREFOX_BIND_IP` and `FIREFOX_HOST_PORT` only to match the intended host exposure. Use a certificate trusted by the client and matched to the address clients use.

The standalone Traefik override removes the published host port. It forwards over HTTPS to Firefox’s internal port with `firefox-backend@file` by default. The Gluetun Docker-label route and VLAN file-provider example use the same verified transport. Install the certificate chain at `/config/certs/web-fullchain.pem` and the separate private key at `/config/certs/web-privkey.pem`. On the host, those files belong under `FIREFOX_DATA_PATH/config/certs/`. Give the configured Firefox user access to both and restrict access to the key. A certificate from your local CA can cover both the backend DNS name and the direct-access name or IP. For direct loopback access, include `127.0.0.1` as an IP SAN and trust that CA on the browser machine.

For proxied access, copy the [transport example](services/networking/traefik/config/firefox-backend.yaml.example) to `TRAEFIK_DATA_PATH/dynamic/firefox-backend.yaml`. Put only the public issuing CA certificate at `TRAEFIK_DATA_PATH/dynamic/firefox-backend-ca.crt` and match `serverName` to the Firefox certificate’s DNS SAN. Traefik uses that name for backend verification even when it connects to a container or VLAN IP. Use one transport per distinct backend identity. The browser-facing Traefik certificate must cover the public route hostname. [Firefox authentication and certificate documentation](https://github.com/jlesage/docker-firefox#web-authentication)

### VPN gateway modes

For VLAN-capable networks, the recommended deployment uses Gluetun’s `macvlan.yaml` on an existing external macvlan network with a reserved static IP. Gluetun stays off `arr-proxy` and Docker proxy networks. Firefox and qBittorrent share Gluetun’s actual network namespace. Traefik routes directly to Gluetun’s reachable VLAN address using the [file-provider templates](services/networking/gluetun/config/traefik/). The qBittorrent example targets HTTP port `8080`. Firefox targets HTTPS port `5800` and uses its verified backend transport.

A router with `tls: {}` enables TLS. Supply a matching certificate or applicable TLS configuration. To independently request one, configure an ACME certificate resolver for the router. An Arr client can reach qBittorrent using the permitted VLAN endpoint or reverse-proxied URL.

For a bridge deployment, keep Gluetun’s base bridge, then select one of these ingress modes.

| Gluetun ingress mode | Select in the Gluetun project |
| --- | --- |
| VPN only | No ingress override. |
| Direct bridge publication | `qbittorrent.yaml`, `firefox.yaml`, or both in either order. Firefox is loopback-only by default. |
| Docker-label proxy on a bridge | `qbittorrent-traefik.yaml`, `firefox-traefik.yaml`, or both in either order. Traefik must join the selected Gluetun proxy network. |
| Isolated VLAN | `macvlan.yaml` only, with the file-provider routes if needed. |

Use one gateway mode. Keep the applications’ standalone Traefik overrides out of VPN deployments. Gluetun owns ingress and the clients publish no independent ports or networks. The qBittorrent torrent listener is never published through the Docker host in VPN mode.

Keep Gluetun’s firewall enabled. Set `FIREWALL_INPUT_PORTS` to the internal WebUI ports you need on its default interface, such as `8080,5800` for both. Use the VLAN gateway or upstream firewall to restrict source clients to Traefik and explicitly permitted API or management devices. Set `FIREWALL_OUTBOUND_SUBNETS` only for necessary local destinations and avoid overlap with the VPN tunnel range. `FIREWALL_VPN_INPUT_PORTS` applies to incoming traffic from the VPN side. [Gluetun firewall variables](https://github.com/qdm12/gluetun-wiki/blob/main/setup/options/firewall.md)

Start Gluetun first and verify that it is healthy before starting its clients. This also applies to a combined project. Namespace references use the actual container name and Compose does not manage an implicit startup dependency for `container:` references. Recreate Firefox and qBittorrent after recreating Gluetun so they join the replacement namespace. Compose validation does not exercise VPN routing, firewall enforcement, or leak protection.

### Published host ports and upgrades

| Application | Host port | Container port | Host setting |
| --- | ---: | ---: | --- |
| Firefox | 5800 on loopback | 5800 | `FIREFOX_HOST_PORT` |
| qBittorrent | 8080 | 8080 | `QBITTORRENT_HOST_PORT` |
| RomM | 8085 | 8080 | `ROMM_PORT` |
| Vaultwarden | 8086 | 80 | `VAULTWARDEN_PORT` |
| Mealie | 9925 | 9000 | `MEALIE_PORT` |
| authentik HTTP | 9000 | 9000 | `COMPOSE_PORT_HTTP` |

Existing explicit host port values are retained. Keep Mealie’s `BASE_URL` and Vaultwarden’s `DOMAIN` aligned with the actual browser-facing URL. Migrate `FIREFOX_PORT` and the old Gluetun publication variables to the host-port settings in the new templates. The old variables remain fallbacks. Firefox users must add authentication credentials and update HTTP URLs to HTTPS. Users with older pinned Firefox tags should confirm that the image supports upstream web authentication before enabling access.

qBittorrent’s internal listener stays at `8080` in every supported mode. An old standalone `QBITTORRENT_WEBUI_PORT` setting serves as a host mapping fallback. Upstream qBittorrent can reject a direct browser Host header whose explicit port differs from its listener. Use direct port `8080` for WebUI access or put it behind the documented HTTPS route. Keep upstream request validation enabled. Verify direct API clients that use a custom mapped port before relying on it. [LinuxServer qBittorrent port guidance](https://github.com/linuxserver/docker-qbittorrent#webui_port-variable)

The former qBittorrent and Gluetun shared-network overrides have been removed. Move consumers to the permitted VLAN endpoint or reverse-proxied URL before switching. Keep existing storage directories, volumes, database versions, and keys.

### Docker socket access

- **Arcane** requires host-level trust because it manages Docker. Its base keeps the socket and its existing PostgreSQL setup.
- **Homarr** runs as a dashboard with its standard app data. Add `overrides/docker.yaml` to use Docker integration.
- **authentik** runs its worker as the image’s default user in the base. Add `overrides/docker.yaml` for automatic local Docker outpost creation and updates. The override restores root worker execution and socket access. For manual outposts, deploy and update those containers separately. The identity provider and embedded outpost can use the base. On upgrades, verify that image UID 1000 can access the worker’s existing bind-backed directories before switching away from the root override. [authentik Docker integration](https://docs.goauthentik.io/add-secure-apps/outposts/integrations/docker/)
- **Traefik** uses a local socket by default. The optional `overrides/socket-proxy.yaml` switches discovery to a proxy on a private internal network with no published port. It allows read access to container discovery, events, ping and version endpoints. Other API sections and write requests stay disabled.

A socket bind mount with `:ro` does not make Docker API operations read-only. Treat direct socket access as host-level trust.

## Deployment patterns

| If you want to… | Start here |
| --- | --- |
| Run one app | Start with the [catalog](#application-catalog) and use the app’s base file. |
| Put an app behind a reverse proxy | Use [Traefik](services/networking/traefik/) and the app’s proxy override where available. |
| Manage several apps as one project | Follow the [modular Compose guide](https://bunyx.cc/guides/docker/compose/master-compose/). |
| Connect Home Assistant to an MQTT broker | Follow the [Home Assistant and Mosquitto guide](https://bunyx.cc/guides/self-hosting/automation/homeassistant-mosquitto/). |
| Build an Arr stack | Pick the [media apps](services/media/) you need. Add [qBittorrent](services/downloads/qbittorrent/) and [FlareSolverr](services/networking/flaresolverr/) where they fit. The app directories supply the pieces for the stack. |
| Route a download client or browser through a VPN | Start with the [Gluetun guide](https://bunyx.cc/guides/self-hosting/networking/gluetun/) and the app’s Gluetun override. |
| Run VPN-connected apps on an isolated VLAN | Follow the [Gluetun VLAN guide](https://bunyx.cc/guides/networking/vpn/gluetun-vlan/) and use the [Traefik file-provider examples](services/networking/gluetun/config/traefik/) if you need web access. |

## Persistent storage

Most apps use **bind-backed named volumes** for settings and data. Compose refers to a volume by name, and the volume points to a folder you choose on the host. This makes it easier to find your files and decide what to back up. Shared media may use a direct bind mount.

Create the required host folders before starting an app. Give its container account the access it needs, and back up your persistent data. When moving an existing install, preserve its databases, app data, configuration, and encryption keys. Check the host paths and volume names before starting the new deployment.

## Requirements

- Docker Engine and the Docker Compose plugin. Check your version with `docker compose version`.
- Docker Compose **2.24.4 or newer** for files that use `!override`. Use that as the baseline if you plan to use repository overrides. Basic `include` support was introduced in Compose 2.20.0. [Compose merge reference](https://docs.docker.com/reference/compose-file/merge/) · [Compose include reference](https://docs.docker.com/reference/compose-file/include/)
- App-specific host support where needed. Home Assistant’s Compose file uses privileged mode and offers optional USB passthrough. Zerobyte needs FUSE, and Gluetun needs `/dev/net/tun` and the `NET_ADMIN` capability. Check the selected files before deploying.

## Validation

Install Python 3 with PyYAML and run `python tests/validate.py` from the repository root. The script uses a temporary workspace and synthetic app-local dotenv files. It inspects resolved Compose models, checks supported combinations and master includes, and checks port bindings, network isolation, required inputs and the repository’s ignore rules. Push and pull request CI is configured to run the same suite against Compose 2.24.4 and 2.40.3. At release-candidate review, the suite passed on 2.40.3. Version 2.24.4 is the documented feature floor and still requires a passing CI run. These checks require the Compose CLI and do not start containers.

## Documentation

BUNYX-Docker is the source for the maintained Compose files. [BUNYX Guides](https://bunyx.cc/guides/) is where I publish detailed installs, integration walkthroughs, and video show notes.

## Security and project status

- Keep real `.env` files, keys, and credentials out of Git. Replace example domains and credentials before deploying.
- Review the selected Compose files and overrides, including host ports, mounts, and privileges. Docker socket access grants extensive control over the host. Keep sensitive admin interfaces on trusted networks or behind appropriate access controls.
- Test your chosen setup before relying on it. Some published configurations still need full runtime testing.

## Contributing and licensing

If you have a fix or an idea, open a pull request and include the app, the files involved, and what you checked. Share sanitized examples and keep changes focused so they’re easy to review.

Original Docker Compose configurations, environment templates, validation scripts, and other original technical contributions in this repository are available under the [MIT License](LICENSE). Third-party applications, images, and materials remain subject to their respective upstream licenses.

### Branding

BUNYX, BUNYXcc, CESRB Creative, and their associated logos, artwork, and brand assets are excluded from the MIT license. All rights in these brand assets are reserved by their respective owners. No trademark or branding rights are granted by the license, and use of the configurations does not imply affiliation, sponsorship, or endorsement by BUNYX or CESRB Creative LLC.

---

[Website](https://bunyx.cc/) · [Guides](https://bunyx.cc/guides/) · [All Links](https://bunyx.cc/links/)

Maintained by **BUNYXcc** · Operated by **CESRB Creative LLC**

**BUNYX** · Gaming ♡ Tech ♡ Chaos  
**CESRB//BUILT** · Create on your own terms.
