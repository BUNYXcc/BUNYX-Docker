# PalTools API

**Optional and trial-only.** Use the [private Traefik procedure](../deploy/README.md). The Python process is an internal upstream for a private Traefik entrypoint. Keep a single replica, the loopback-only HTTP listener and no Docker port mappings. Never serve the dashboard with a generic web server on a network. For offline browsing open the local [web entry point](../web/index.html) from an authorized device.

## Authentication and boundaries

1. Require the NetBird owner-device policy, private DNS, existing private HTTPS binding and interface firewall described in the deployment guide. Traefik checks the TCP peer against exact owner /32 addresses. The API shares the host network namespace and binds only 127.0.0.1:18765. This also gives the process network reachability to host services. Keep its image and host trusted.
2. The API requires a loopback source, a separate random Traefik header credential, exact Host, HTTPS scheme and a single forwarded owner address for every route. Trusted mode does not ask for a login. Authentik mode additionally requires a verified immutable owner UID from the private forward-auth middleware. Both map to the one configured game PlayerUId.
3. The browser obtains a random per-process CSRF token via authenticated status. For writes, the API requires exact HTTPS Origin, a single matching token, plain JSON, a bounded body and a known operation shape. Reload after restarting the API. There is no CORS grant. Script and stylesheet sources are local, framing is denied and no inline code is permitted. The API bounds body lengths and connection timeouts. The single internal worker handles one request at a time. This serialization protects the request slot without imposing an owner gameplay cooldown.
4. The API filesystem includes the private mailbox, its own audit ledger, static web files, two distinct read-only credentials and its container files. Do not mount the game save, Docker socket, host credentials, Palladium state or REST credentials. Keep the private bridge and state directories inaccessible to other users. Directory write access to the mailbox is privileged.

## Protocol

- After live boundary approval, authenticated `GET /api/status` supplies `csrf`, `ownerId`, recent `actions` and the latest known `result`. Fresh matching status adds the online roster, enabled operation names and Lua heartbeat metrics. The heartbeat declares the configured game, loader and framework pins. It cannot independently attest the binaries. Uptime measures the module lifetime. CPU is the cgroup v2 usage delta in percent of one core. Memory is cgroup usage in bytes. Unavailable observations can be null. Verify gameplay, Docker limits, archives and UDP separately.
- `POST /api/actions` requires `Content-Type: application/json` and `X-PalTools-CSRF` from the same authenticated page. Provide only `id` (a fresh nonzero 32-hex request ID per deliberate action), `command`, `target` (an online 32-hex PlayerUId) and `args` (an array of canonical string tokens). No command strings, aliases, account overrides, arbitrary paths or engine names are accepted.
- A missing heartbeat, future time, age over 30 seconds, unknown build, mismatched pins or wrong owner disables submission. Both the API and the game check operation and recipient. The Lua dispatcher rechecks ownership, module availability and the relevant engine conditions. The API does not infer those facts from metadata.
- A `202` acknowledges **queue publication only**. Poll for a matching result ID. `reply` includes the command handler's message, which can report uncertainty. `refused` means the handler rejected a request. Recheck the game before repeating any operation. A single latest-result file can be superseded by a later callback. If no matching result arrives, stop and reconcile the effect. A kit is a sequence of distinct requests and can succeed partially.
- A `409` duplicate never publishes another operation. A busy slot, offline trial or storage issue produces `503`. Do not automatically retry or mint a new ID after an ambiguous response. A deliberate repeat uses a different ID.

| Name | Arguments |
| --- | --- |
| `give`, `count` | Exact catalog item ID and quantity 1–9999 for give. Count takes the ID only. |
| `pal.spawn`, `pal.give` | Exact species ID and level 1–100. Wild spawn and experimental capture are separate. |
| `pal.list`, `base.workers` | Optional page 1–999 |
| `pal.inspect` | 12- or 32-hex loaded Pal ID, optionally page 1–4 |
| `xp` | Positive signed 32-bit integer exactly representable as a single-precision float |
| `tech.points`, `tech.ancient` | 1–9999 manuals. Recipients must consume them. |
| `heal`, `tp`, `base.status` | Empty argument list. For teleport, choose a player other than the owner. |
| `god` | `on` or `off` |

Additional chat-only operations, destructive changes and arbitrary Palladium calls have no web route. Never use this interface to send credentials.

## File transport and recovery

Palladium 4.27.6 has a local action queue for its full capability set. Sharing that queue with the web service would also grant permission and bridge management capabilities. The narrower PalTools mailbox uses the same file-based approach. It shares only a fixed, structured operation with the allowlisted Lua dispatcher. The game never accepts a browser-supplied caller identity. No network listener or synchronous HTTP request is introduced inside UE4SS.

Each fresh dashboard trial creates a 256-bit random key. Both processes mount it read-only outside the mailbox. The API prefixes only the private request with this key. Lua consumes and rejects requests missing the correct credential before any dispatch. Do not display or log the mailbox. Responses and status stay inside the UID-restricted directory.

The API commits each validated ID to `/state/audit.sqlite` before publication. It writes the complete request into a private temporary file and uses a no-overwrite hard link to `/bridge/next.req`. Require local filesystem support for SQLite locking, fsync, hard links and atomic rename. The game removes the slot before execution. A crash can leave a spent ID with an uncertain or missing effect. The system prefers a missed command over replay. Never restore an old ledger into a live trial or manually requeue a command. On unexpected storage errors, stop the dashboard and trial, inspect the ledger and game state privately and start from a clean trial copy.

The private ledger contains IDs, command, validated arguments, timestamp and observed status. It persists across API container recreation with the same state directory. It never stores credentials or raw HTTP bodies. Rejections log method and status only. The game keeps a separate command audit. Retain the ledger for the life of the trial, monitor disk use and protect any archived copies as sensitive player data.

## Validation

From `services/gaming/palworld/paltools` run `python3 -B api/test.py`. The tests use real HTTP parsing over in-memory streams with synthetic identities and temporary SQLite files. They cover missing or spoofed identity, proxy source, origin and CSRF checks, static path rejection, invalid arguments, invalid recipients, stale or mismatched status, module disablement, intentional repeats, busy slots and duplicate IDs across restarts. No listener is opened. See the private deployment checklist for NetBird, TLS, optional Authentik and game acceptance tests. Offline checks cannot validate those services or in-game effects.

The Dockerfile pins the [official Python Alpine image](https://hub.docker.com/_/python) by digest and uses only the Python standard library. The PalTools API code is under [AGPL v3](../catalog/license/README.md). Keep the source corresponding to the deployed trial available to its users.
