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

## Networking

- **On its own.** Each base app uses its own bridge network. Host ports are published where the app needs them.
- **Behind Traefik.** Single-container apps with a Traefik override replace their default network with the external proxy network. Apps with private dependencies keep their app network and add the proxy network to the web service. Databases stay off the proxy network. Traefik joins each external network it serves. Check which host ports stay open. For example, Technitium still needs its DNS ports.
- **Between apps.** Use a shared network when it makes sense for the setup. The Arr apps can share `arr-proxy` when their overrides point there. Apps that can reach each other over HTTP or HTTPS can use those endpoints without joining the same Docker network.
- **Through a VPN or VLAN.** qBittorrent and Firefox can share Gluetun’s network namespace. Gluetun handles the VPN connection and app port publishing in that setup. For an isolated VLAN, Traefik’s file provider can send traffic to a reachable VLAN address using the supplied routing examples.

These choices keep the default setup straightforward and make it clear which services can reach one another as you add more.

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

## Documentation

BUNYX-Docker is the source for the maintained Compose files. [BUNYX Guides](https://bunyx.cc/guides/) is where I publish detailed installs, integration walkthroughs, and video show notes.

## Security and project status

- Keep real `.env` files, keys, and credentials out of Git. Replace example domains and credentials before deploying.
- Review the selected Compose files and overrides, including host ports, mounts, and privileges. Docker socket access grants extensive control over the host. Keep sensitive admin interfaces on trusted networks or behind appropriate access controls.
- Test your chosen setup before relying on it. Some published configurations still need full runtime testing.

## Contributing and licensing

If you have a fix or an idea, open a pull request and include the app, the files involved, and what you checked. Share sanitized examples and keep changes focused so they’re easy to review.

This repository currently has no license file. The third-party applications and images are maintained by their respective projects and remain under their own licenses.

---

[BUNYX](https://bunyx.cc) · [CESRB Creative](https://cesrbcreative.com)

Maintained by **BUNYXcc** and operated by **CESRB Creative LLC**.

**BUNYX** · Gaming ♡ Tech ♡ Chaos  
**CESRB//BUILT** · Create on your own terms.
