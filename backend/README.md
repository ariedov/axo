# Axo backend

PocketBase (Go, v0.40) backend for the Axo parent companion app: parent accounts,
child device linking through a QR code, and structured storage of everything the
kid app exports.

Full API contract: [`docs/API.md`](docs/API.md).

## Run

```bash
make build                     # -> ./axo-backend
./axo-backend superuser upsert you@example.com 'a-long-password'
./axo-backend serve --http=127.0.0.1:8090
```

First start applies the schema migration and serves the dashboard at `/_/`.

The server also hands out the parent app when it has a web build: set
`--axoPublicDir=../parent/build/web` (or `AXO_PUBLIC_DIR`) and
`https://<server>/` opens the app, while `/api/...` stays the API. Deep links
fall back to `index.html`; a missing build is not an error, the API then lives
alone. Build the bundle with `flutter build web --release` in `parent/`.

Parent accounts are created by hand (public signup is disabled on purpose).
Parents and children live in families: one family can have several parents and
several child devices, and a family only ever sees its own children.

```bash
./axo-backend family:create "Dleibovych family"      # -> family id
./axo-backend parent:create dad@example.com 'a-long-password' --name David --family=<id>
./axo-backend parent:create mom@example.com 'a-long-password' --name Olena --family=<id>
./axo-backend family:add other@example.com <id>      # move an existing account
./axo-backend family:show <id>                       # parents and children
```

`parent:create` without `--family` starts a new family named after the parent,
which is the right thing for a single-parent household. Signing in as either
parent shows the same children; a parent from another family sees none of them
(the collection rules filter on `@request.auth.family`).

Flags:

- `--http=0.0.0.0:8090` / `:443` etc. — PocketBase's own flag.
- `--axoPublicURL=https://axo.example.com` — base URL used in QR links; set it
  when running behind a proxy, otherwise the request host is used.
- Testing with a phone on the same Wi-Fi: listen on `--http=0.0.0.0:8090` and
  set `--axoPublicURL=http://<your-lan-ip>:8090`, otherwise the QR code points
  at 127.0.0.1 and the phone cannot open it.
- `--dir=./pb_data` — data directory (default `./pb_data`).
- `--axoPublicDir=./pb_public` — directory with the parent app's web build to
  serve at `/` (defaults to `$AXO_PUBLIC_DIR`; nothing is served when unset).
- `--axoFcmCredentials=/path/to/firebase-adminsdk.json` (or `$AXO_FCM_CREDENTIALS`)
  — Firebase service account JSON for push notifications to the child's phone.
  Without it push stays off: parent actions are still recorded in `push_events`
  and delivered on the child's next `/api/axo/changes` pull.

## Run in Docker

The image carries both halves: the Go binary and the parent app built as a
release Flutter web bundle, which the server serves from `/`. The build context
is the **repository root** (the web build comes from `parent/`), and the Flutter
SDK inside the image is pinned by version and checksum.

```bash
cd backend
docker build -f Dockerfile -t axo-backend ..        # or: docker compose build
docker run -d --name axo-backend \
  -p 8091:8091 \
  -v axo_pb_data:/pb_data \
  -e AXO_PUBLIC_URL=https://parent.axo.dleibovych.com \
  -e AXO_SERVER=https://parent.axo.dleibovych.com \
  axo-backend
```

`https://parent.axo.dleibovych.com/` then serves the app, `/api/...` the API,
and both share an origin, so the web app needs no CORS and no second host.
`AXO_SERVER` is the origin compiled into the bundle (`--build-arg AXO_SERVER=...`
to change it for a test build).

The image is a static (cgo-free) binary on Alpine, runs as the unprivileged
user `axo` (uid 10001), keeps all state in the `/pb_data` volume, and the web
bundle at `/pb_public`.

Admin and parent accounts are created against the same volume while the
container is up:

```bash
docker exec axo-backend axo-backend superuser upsert you@example.com 'a-long-password'
docker exec axo-backend axo-backend parent:create dad@example.com 'a-long-password'
```

Or with Compose, which builds, sets the public URL and keeps the volume named:

```bash
AXO_PUBLIC_URL=https://parent.axo.dleibovych.com docker compose up -d --build
docker compose exec axo-backend axo-backend parent:create dad@example.com 'a-long-password'
docker compose logs -f axo-backend
```

The container listens on **8091** (`8090` is left free for a local `serve`),
serves the app at `/` from `/pb_public`, and the API under `/api`.

The image runs from `/`, so PocketBase's default `./pb_data` resolves to
`/pb_data`: `docker exec` commands hit the same database as `serve` with no
extra flags. `AXO_PUBLIC_URL` sets the default `--axoPublicURL`; pass an
explicit `--axoPublicURL=...` to `serve` to override it.

### Publish the image

The image lives on the family's **self-hosted registry**,
`registry.dleibovych.com/axo-backend`, reachable only from the WireGuard `wg0`
network (so publish from a host on the VPN — your machine or the deploy host).
By default `backend/scripts/docker-push.sh` pushes a UTC timestamp tag
(`YYYYMMDDHHMM`, matching the tags already on the registry) plus a moving
`latest`, as an amd64+arm64 multi-arch manifest:

```bash
docker login registry.dleibovych.com          # once; credentials are cached
backend/scripts/docker-push.sh
docker buildx imagetools inspect registry.dleibovych.com/axo-backend:latest
```

`docker compose build` tags the locally built image with the same registry
name, so `docker compose push` is an alternative if you want a one-off push
without the timestamp tag. To control the push:

| Variable    | Default                        | Meaning |
| ---         | ---                            | --- |
| `TAG`       | (unset)                        | Set to push exactly that one tag, e.g. `TAG=latest` or `TAG=202612141600`. |
| `REGISTRY`  | `registry.dleibovych.com`      | Registry host. |
| `IMAGE`     | `axo-backend`                  | Image name. |
| `PLATFORMS` | `linux/amd64,linux/arm64`      | buildx `--platform` list. |
| `AXO_SERVER`| `https://parent.axo.dleibovych.com` | Origin compiled into the parent web bundle (`--build-arg`). |

The build downloads the pinned Flutter SDK inside the image, so the first push
of the day takes a few minutes.

### Push notifications (FCM)

The backend delivers parent actions to the child's phone through the same
Firebase project as the kid app. Put the Firebase Admin SDK service account
file at `backend/secrets/firebase-adminsdk.json` (the `secrets/` directory is
gitignored and dockerignored). Compose mounts it read-only at
`/run/secrets/firebase-adminsdk.json` and points `AXO_FCM_CREDENTIALS` there:

```bash
install -d -m 755 secrets
install -m 640 -o root -g 10001 /path/to/firebase-adminsdk.json \
  secrets/firebase-adminsdk.json
docker compose up -d          # recreates the container with the mount
docker compose logs axo-backend | grep push
```

The log line `push notifications enabled` confirms the key parsed. A missing or
malformed key logs `push notifications disabled: …` instead; events still reach
the phone on its next `/api/axo/changes` pull. The container runs as uid/gid
`10001`, so the mounted file must be readable by that group. To keep the key
outside the repository, set `AXO_FCM_SECRETS_DIR` to a directory that contains
`firebase-adminsdk.json`.

## Agent access (MCP)

The backend **ships a read-only MCP server** so an agent can inspect a family's
current and past progress. It runs **inside the backend** — there is no separate
service, config, or port. The MCP endpoint is `https://<host>/mcp`, right next
to the app and the API on the same origin. It is read-only by construction:
every tool is a read, the provider only ever queries, and any change to the
child's data still has to come from the parent app.

Each agent uses a **family access key**, created in the backend's `mcp_keys`
collection (admin-only, in the PocketBase dashboard). The key is bound to one
family, and the backend scopes every read to that family server-side — so a key
can only ever see its own household. **No parent password is involved.**

### Keys

Create one `mcp_keys` record per family in the PocketBase dashboard (as
`admin@…`, not a parent). Leave the `key` field **blank** and the backend
**auto-generates** a strong 40-character key; it is written to the `key` field,
so you can **copy it straight from the record row** and hand it to your agent.
You can also type your own key (at least 24 characters). The MCP server
authenticates against the key's **sha256 hash** (`keyHash`, hidden). Note the
plaintext is kept in the `key` field for dashboard convenience (the `mcp_keys`
collection is admin-only), so a DB reader can recover it; if you need the secret
to never be storable, you'd manage the key out-of-band instead.

Dashboard: **Collections → mcp_keys → New record** with `family` (required),
`label` and `enabled` (`key` optional — blank auto-generates). The `keyHash`
field and `enabled` flag let you see a key is active; editing the `label` or
`enabled` does **not** rotate the key. To revoke an agent, delete the record or
set `enabled = false`. To rotate a key, set a new `key` value (the old one stops
working immediately).

### Connect an agent

The MCP endpoint is on the backend's own origin — no extra service to run. Hand
the key to the agent and configure it as a bearer token:

```
# client config (Claude Code / similar)
mcpServers:
  axo:
    type: http
    url: https://<host>/mcp
    headers:
      Authorization: Bearer Mq5b...
```

`?access_token=<key>` also works for clients that cannot set headers. A missing,
unknown or disabled key answers `401`.

### Tools

All are read-only; child ids come from `list_children`.

| Tool | Returns |
| --- | --- |
| `list_children` | The family's devices (id, name, platform, link/upload times). |
| `get_child_state` | A child's current state: points, strikes, penalty, streak/game/completion prefs, Axo bond/energy, games played, lifetime points, timer minutes. |
| `get_day_history` | Per-day completion history (completed/total, bonus, highlight, locked), optional `from`/`to` date bounds. |
| `get_day_details` | Task-by-task status for one calendar `day`. |
| `list_tasks` | The child's current task definitions. |
| `get_goal_history` | Goals and rewards (cost, completedOn, archived). |
| `get_game_plays` | Games played, optional `from`/`to`. |
| `get_timer_sessions` | Focus/study timer sessions, optional `from`/`to`. |
| `get_badges` | Badges earned. |
| `get_strike_history` | Strike/forgive commands and whether the phone applied them. |

### Local run

The MCP endpoint is part of the normal server, so nothing extra to run:

```bash
make build
./axo-backend serve --http=127.0.0.1:8090
# agent connects to http://127.0.0.1:8090/mcp with Authorization: Bearer <key>
```

## Deploy notes

- One binary plus its `pb_data` folder. Put it behind Caddy/nginx with TLS:
  the QR page must be HTTPS so phones open it without warnings, and the whole
  site (app + `/api`) is one upstream — `parent.axo.dleibovych.com` → `:8091`.
- `axoPublicURL` should be the public HTTPS origin.
- The image is published to `registry.dleibovych.com/axo-backend` (see
  *Publish the image* above); a server on wg0 pulls
  `registry.dleibovych.com/axo-backend:latest`.
- Back up `pb_data` (PocketBase has its own backup command and dashboard page).

## Layout

```
main.go                      PocketBase bootstrap + flags
internal/axo/                format-2 export parsing -> flat rows (+ tests)
internal/server/             custom HTTP API: link/new, link/claim, link page,
                             upload, device/me, changes (+ device token auth),
                             strikes, the web app at /, and the /mcp endpoint
internal/mcp/                read-only MCP server: key auth, tools (+ tests)
migrations/                  schema (collections, rules, indexes)
testdata/export.json         sample format-2 export used by tests and smoke.sh
scripts/smoke.sh             end-to-end check against a running instance
scripts/docker-push.sh       build + push the image to registry.dleibovych.com
```

## Tests

```bash
make test          # go test ./...
make smoke         # against a running server (see scripts/smoke.sh)
```

`smoke.sh` creates a parent account, links a device with a code, uploads
`testdata/export.json` twice (the second import must be a no-op), checks the
parent sees the rows, applies a parent verification and reads it back through
`/api/axo/changes`.
