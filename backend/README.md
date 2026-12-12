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

Parent accounts are created by hand (public signup is disabled on purpose):

```bash
./axo-backend parent:create dad@example.com 'a-long-password' --name David
```

Flags:

- `--http=0.0.0.0:8090` / `:443` etc. — PocketBase's own flag.
- `--axoPublicURL=https://axo.example.com` — base URL used in QR links; set it
  when running behind a proxy, otherwise the request host is used.
- Testing with a phone on the same Wi-Fi: listen on `--http=0.0.0.0:8090` and
  set `--axoPublicURL=http://<your-lan-ip>:8090`, otherwise the QR code points
  at 127.0.0.1 and the phone cannot open it.
- `--dir=./pb_data` — data directory (default `./pb_data`).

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
