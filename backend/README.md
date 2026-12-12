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

## Run in Docker

```bash
docker build -t axo-backend .
docker run -d --name axo-backend \
  -p 8091:8091 \
  -v axo_pb_data:/pb_data \
  -e AXO_PUBLIC_URL=https://parent.axo.dleibovych.com \
  axo-backend
```

The image is a static (cgo-free) binary on Alpine, runs as the unprivileged
user `axo` (uid 10001), and keeps all state in the `/pb_data` volume.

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

The container listens on **8091** (`8090` is left free for a local `serve`).

The image runs from `/`, so PocketBase's default `./pb_data` resolves to
`/pb_data`: `docker exec` commands hit the same database as `serve` with no
extra flags. `AXO_PUBLIC_URL` sets the default `--axoPublicURL`; pass an
explicit `--axoPublicURL=...` to `serve` to override it.

## Deploy notes

- One binary plus its `pb_data` folder. Put it behind Caddy/nginx with TLS:
  the QR page must be HTTPS so phones open it without warnings.
- `axoPublicURL` should be the public HTTPS origin.
- Back up `pb_data` (PocketBase has its own backup command and dashboard page).

## Layout

```
main.go                      PocketBase bootstrap + flags
migrations/                  schema (collections, rules, indexes)
internal/axo/                format-2 export parsing -> flat rows (+ tests)
internal/server/             custom HTTP API: link/new, link/claim, link page,
                             upload, device/me, changes (+ device token auth)
testdata/export.json         sample format-2 export used by tests and smoke.sh
scripts/smoke.sh             end-to-end check against a running instance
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
