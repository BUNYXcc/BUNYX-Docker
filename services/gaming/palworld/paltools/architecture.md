# Architecture and extraction plan

The game works without a dashboard. In-game authorization comes from the original player-ID setting. Private Traefik restricts access to owner NetBird peers mapped to that same ID. Authentik is optional. Only the optional isolated trial shares a mailbox. There are no new game hooks, sockets, client files or publicly routed admin services.

## Components

| Component | Responsibility |
| --- | --- |
| [Core](../config/paltools/mod.lua) and [policy](../config/paltools/policy.lua) | One nonzero owner, disabled keys, typed module entry points, recipient checks and private audit. |
| [Chat](../config/paltools/commands.lua) | Parser, short names, friendly names, help and pagination. Resolves exact online IDs or unique names from Palladium's presence cache. |
| Modules | [Grants](../config/paltools/grants.lua), [Pal commands](../config/paltools/pals.lua), [private game adapter](../config/paltools/owned.lua), [player](../config/paltools/player.lua), [recipes](../config/paltools/technology.lua), [base](base.md), [search](../config/paltools/search.lua). |
| [Metadata](catalog/README.md) | Reproducible local tables, hashes, notices and build boundaries. No third-party artwork in the repository. |
| [API](api/README.md) and [mailbox](../config/paltools/bridge.lua) | Structured requests and short-lived status. Durable ID ledger in the API. Dedicated directory shared with the trial. |
| [Dashboard](web/index.html) | Local web assets, private status and operations when authenticated. Browser-local favorites and presets. |
| [Reference](web/reference.js) | Search, field validation and command generation without a backend. |
| [Docker](../config/Dockerfile) and [private access](deploy/README.md) | Standalone native image, disposable world and optional dashboard stack. |

## Integration boundary

Palladium 4.27.6 already polls `.state/bridge-actions.jsonl` for tab-separated operations. The raw queue dispatches capabilities directly and is trusted as a local operator. Exposing it would grant more authority than the UI requires. The trial leaves that queue private. Its [build patch](../config/paltools/install.sh) uses the existing 500 ms dispatch tick, a separate single-request mailbox and the loaded module's framework API. It grants no raw nodes, uses only the PalTools module list and exempts only the owner from the mod-command throttle. The original Palladium target and XP source remain unchanged.

The browser submits a structured action. The API authenticates the caller, validates the schema, checks a fresh owner/build/roster heartbeat and commits a unique request ID before atomic publication. Lua consumes the request before dispatch and checks its private trial key, age, owner, online target, operation and arguments. It then follows the same command implementation as chat. No command string, dynamic function name or script is evaluated. Trust rests on the private directory permissions and the read-only credential mount. Protect the host and restrict Docker access.

The heartbeat is evidence that the Lua poll ran. Versions identify the pinned trial and checked manifest. Uptime starts at module load. CPU derives from cgroup v2 usage deltas and memory from `memory.current`. Absent metrics are unknown. The last reply can be overwritten by another callback. Neither the poll nor a queued response proves the game accepted an operation. The API ledger prevents replay of a submitted ID across process restarts. A failure after recording may leave an uncertain operation. Reconcile the world before sending another. Kits consist of separate grants, without transactional rollback.

The game writes `palladium-private/logs/paltools.log` with epoch time, caller and target IDs, command key and processing stage. `ack` indicates a successful framework callback. `reply` only indicates a response. No raw chat arguments or passwords are written there. The upstream bridge logs can contain chat. Keep them private, collect before trial removal and review available disk space through long runs. The dashboard ledger contains validated arguments and IDs, never auth headers.

## Offline checks

From the Palworld directory, with Docker Compose, Bash, Python 3, Lua 5.4 and BuildKit available, use the following. The container extraction tests replace the game entrypoint and use no network. They do not load native game code. The baseline image is preserved under a separate tag.

```bash
set -euo pipefail
python3 -B validate.py
python3 -B paltools/deploy/check.py
python3 -B paltools/catalog/test_metadata.py
python3 -B paltools/api/test.py
lua5.4 paltools/catalog/test.lua
lua5.4 paltools/test-pals.lua
docker build --target palladium -t bunyx-palladium-check:local config
bash palladium/test.sh bunyx-palladium-check:local
docker build --target paltools -t bunyx-paltools-check:local config
bash paltools/test.sh bunyx-paltools-check:local
docker build -t bunyx-paltools-ui-check:local paltools
```

Open `web/index.html` locally with its sibling files intact. Verify search, mobile navigation, filters, creation of a kit and a Pal preset, clipboard fallback and references. With no backend, execution must be unavailable. Validate the working deployment separately using the [founder checklist](README.md#founder-acceptance-checklist).

## Release and independent project

1. Preserve the Git history of `config/paltools/`, `config/xp.lua`, `paltools/`, the image integration and tests when separating BUNYX PalTools. Move Lua into a core package, keep the Palladium adapter versioned separately and retain matching source and notices for the web and metadata components.
2. Freeze a small contract for command IDs, arguments, build ID, heartbeat and request/result formats. Run contract tests against chat, web validation and the packaged Lua fixture. Keep the SDK as reference only. Do not ship extracted game assets, local state or any private environment.
3. Tag tested combinations of Steam build, native loader digest, Palladium commit and data checksums. Publish the corresponding source, notices, tests and manifests together. Replace this module's local build inputs with reviewed checksummed release artifacts only after identical offline and isolated Xbox tests. Preserve the original Palladium target and never migrate test worlds.
4. Keep the site's NetBird, Authentik, storage, backup, Compose settings and secrets out of the upstream project. Retain an opt-in deployment wrapper here. Recheck setup, permissions, native function shapes, identifiers, persistence and rollback on every upgrade.


For reproducible screenshots install the development-only Playwright Python package 1.62.0 and Chromium on a workstation. From the Palworld module run `python3 -B paltools/preview.py /tmp/paltools-previews`. The smoke test loads the HTML, CSS and JavaScript in memory without a network, checks that live controls are disabled and generates 18 PNGs covering six views at phone, tablet and desktop sizes. Local file navigation was blocked in the cloud browser, so verify direct file opening and clipboard access on the intended device.
