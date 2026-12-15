# Axo backend API

PocketBase server for the Axo parent companion app. Parents and children are
grouped into families: a family holds several parent accounts and several child
devices, and a family never sees another family's children or data.

Base URL: wherever the binary is served (`http://127.0.0.1:8090` in dev).

## Auth

| Who | How |
| --- | --- |
| Parent app | PocketBase user auth (`users` collection, email + password). Signups are disabled; accounts are created by hand (`parent:create`) and belong to a family. |
| Kid app | Per-device token returned once by `POST /api/axo/link/claim`, sent as `Authorization: Bearer axo_…`. |
| Admin | PocketBase superuser (`_superusers`), dashboard only. |

Parent requests use the normal PocketBase REST API with
`Authorization: <user token>`. Row access is enforced by collection rules
through the caller's family: `users.family` → the family's `devices` →
`device.family` for everything hanging off a device.

- A parent sees every device of their family, whoever linked it.
- A parent sees nothing outside their family: listing returns no rows, and a
  single record of another family answers `404` exactly like a missing one.
- `users` records are read-only for parents, so nobody can move themselves into
  another family.
- A parent whose account has no family sees an empty list, not an error.

## Kid app contract

### 0. Families

Every `devices` record carries `family`, and every `link_codes` record carries
the family of the parent who generated it, so a code claimed by a phone joins
that family no matter which parent showed it. Parent accounts are created with
`parent:create` (`--family=<id>` to join an existing household) or moved with
`family:add <parent-email> <family-id>`.

### 1. Deep link

The parent app shows a QR code with `https://<server>/link/<CODE>`. Scanning it
opens that page, which redirects to:

```
axo://connect?code=<CODE>&server=https://<server>
```

The kid app must register the `axo` scheme for `connect` and treat both the URL
and the raw code as linking input.

### 2. Claim the code

```
POST /api/axo/link/claim
Content-Type: application/json

{"code": "ABCDEFGHJKLM", "name": "Марта", "platform": "android", "appVersion": "1.2.18", "device": "p3sjqczhtaunffz"}
```

`code` is required, the rest is optional (`name` defaults to `Axo`,
`platform` to `other`). A code is single use and expires 10 minutes after it was
created.

`device` is the record the phone had before a parent unlinked it. When that
record still belongs to the code's family and is unlinked, the phone takes it
over — same `deviceId`, same history and points, and the parent's name for the
child survives. A device that is still linked is never taken over: the claim
creates a new one instead.

`200 OK`

```json
{
  "deviceId": "p3sjqczhtaunffz",
  "deviceName": "Марта",
  "token": "axo_9f2…",
  "server": "https://axo.example.com"
}
```

Store `token` securely (Android Keystore / iOS Keychain). It is shown only
once and cannot be recovered.
Errors: `404` for unknown, used or expired codes; `429` after 20 claim attempts
per minute from one IP.

### 3. Upload an export

```
POST /api/axo/upload
Authorization: Bearer axo_9f2…
Content-Type: application/json
X-Axo-App-Version: 1.2.18

<the exact contents of axo-YYYY-MM-DD.json>
```

The body is the unmodified backup file; the server parses it and stores the
structured rows. Repeat uploads merge: days, task statuses, goals, plays,
timers and badges are upserted, so uploading an old file twice changes nothing.
A task missing from the newest day snapshot is treated as deleted in the app and
archived server-side.

`200 OK`

```json
{"uploadId":"…","deviceId":"…","importedAt":"…","exportedAt":"…","day":"2026-12-12",
 "days":2,"tasks":3,"statuses":5,"goals":1,"plays":2,"timers":1,"badges":1}
```

Limits: 25 MB body, `app` must be `axo`, `format` 1 or 2. The raw file is kept
in the `uploads` collection for audit.

### 4. Pull parent changes (recommended before uploading)

```
GET /api/axo/changes?since=2026-12-12T09:00:00Z
Authorization: Bearer axo_9f2…
```

Returns `tasks`, `taskStatuses`, `days` and `goals` rows updated after `since`
(all rows when `since` is omitted), the child's `strikes` and `pointCommands`
that are still pending, any parent `events` still waiting to be acked, plus
`serverTime` and the current `state`. Apply those before exporting, otherwise a
stale export can undo a verification the parent made in the last few minutes.
The server protects parent edits newer than the upload's `exportedAt`: task
definitions and goals (`source == "parent"`, for a rename, reprice or archive
the parent just made) and status rows (`updatedBy == "parent"`) are kept over an
upload that predates them.

For goals, `archived: true` means "remove this goal on the phone"; an active row
joins or edits the local goal list, keeping its `completedOn`. `goals` rows are
the parent's authoritative edits, so pull them before uploading and let the
phone, not a stale export, keep a newer parent goal.

`events` is the outbox of parent actions (new/edited/archived tasks, a task
marked ready or verified, a strike, a point award or retraction, a goal added,
edited or archived) that the phone has not acked yet. Each row is
`{id, kind, data}` with a structured `data` payload (task/goal id and name,
points or signed delta, day, who gave a strike, the reason for a point change).
A row appears here until it is acked with `/api/axo/events/applied` — exactly
like `strikes` — so a missed push is still delivered by the next pull, and the
phone's event-id ledger stops a duplicate.

### 4a. Register for push notifications

The phone's FCM token is registered with the device token. One subscription per
device; calling it again rotates the token.

```
POST /api/axo/push/register
Authorization: Bearer axo_…
{"token":"<fcm-token>","platform":"android"}
```

`200 OK` → `{"registered":true}`. When a parent action happens, the server
writes the `push_events` row described above and, if a subscription exists,
fires a **data-only** FCM message — `app` (`"axo"`, so the phone ignores other
messages in the same Firebase project), `event`, `kind`, plus fields such as
`taskId`, `taskTitle`/`title`, `goalId`, `cost`, `points`, `day`, `by` — so the
phone can render its own localized copy and show an OS notification while the
app is closed. Without credentials
(`--axoFcmCredentials` unset) events are still recorded but no push is sent;
the pull delivers them anyway.

### 4b. Acknowledge events

```
POST /api/axo/events/applied
Authorization: Bearer axo_…
{"ids":["<eventId>",…]}
```

Marks the given events acked (`{"applied":n}`) so they stop appearing in
`/api/axo/changes`. Ids of another device are ignored.

`taskStatuses` rows carry `updatedBy`: `kid` for a row the phone's own upload
wrote, `parent` for a row changed in the parent app or replayed by a restore.
The kid app skips `kid` rows when merging: they are echoes of its own state, and
applying them would raise a task the child had just sent back to pending.

Task rows use the kid app's own task ids (`taskId`), so a parent-created task
arrives with `source: "parent"`, and `archived: true` means "remove this task".

## Parent app endpoints

Plain PocketBase REST/SDK calls. Handy filters (`filter` is a PocketBase filter
expression):

| Screen | Query |
| --- | --- |
| Devices | `GET /api/collections/devices/records?sort=name` |
| Device state | `GET /api/collections/device_state/records?filter=device="<id>"` |
| Tasks | `GET /api/collections/tasks/records?filter=device="<id>" && archived=false&sort=created` |
| Today's statuses | `GET /api/collections/task_statuses/records?filter=device="<id>" && day="2026-12-12"` |
| History | `GET /api/collections/days/records?filter=device="<id>"&sort=-day` (page through: `perPage` maxes at 500) |
| A past day | `GET /api/collections/task_statuses/records?filter=device="<id>" && day="2026-09-20"` |

Create a task (parent):

```json
POST /api/collections/tasks/records
{"device":"<id>","taskId":"<uuid v4>","title":"Прибрати кімнату","points":4,
 "icon":"star","optional":false,"todayOnly":false,"weekdays":[1,2,3,4,5],
 "source":"parent"}
```

Rename a child (the kid device reports itself as "Axo"; the parent app gives it
a household name). The name is trimmed, must not be blank, and the child's own
`/api/axo/device/me` reports the new value:

```
PATCH /api/collections/devices/records/<deviceId>
{"name":"Mia"}
```

Mark ready / verified:

```
PATCH /api/collections/task_statuses/records/<statusId>
{"status":"verified","updatedBy":"parent"}
```

If the child has not uploaded today yet there is no status row; create one with
`device`, `day`, `taskId`, `status`, `title`, `points`, `optional` and
`updatedBy: "parent"`. The child's next upload only overwrites it when the
export is newer than that edit, and then the row becomes `updatedBy: "kid"`
again.

Remove a task: `PATCH /api/collections/tasks/records/<id>` with
`{"archived": true}` (keeps history).

### Restore a backup (parent)

A parent can replay any `axo-*.json` the kid app exported — including one from
months ago — into a child's history:

```
POST /api/axo/import
Authorization: <parent token>
{"device":"<id>","export":{ …the file as JSON… }}
```

The file wins for the days it mentions: `days`, `task_statuses`, `goals`,
`game_plays`, `timer_sessions` and badges are overwritten with the file's
values, even over a parent's later verification. That is the point of a restore.

It is deliberately narrow otherwise: nothing the file does not mention is
deleted, task definitions are only *created* (an existing task keeps its title,
points and archived flag, so an old file cannot resurrect a deleted task or
undo a rename), and settings — points, strikes, penalty points, preferences —
stay as the phone last reported them. Re-importing the same file changes
nothing.

`200 OK` returns the same counters as an upload (`days`, `statuses`, `tasks`,
`goals`, `plays`, `timers`, `badges`).

On the server itself the CLI does the same without a token:

```
./axo-backend import <deviceId> axo-2026-09-23.json
```

### Strikes

A strike travels to the child as a command, like a parent-created task: the
parent app writes a row, the child's app applies it to its own state (strike
count, penalty points, Axo's reaction) and acks it. The kid app stays the only
writer of `device_state`, so an upload can never undo a parent's strike.

Give a strike, or forgive the current ones:

```json
POST /api/collections/strike_commands/records
{"device":"<id>","action":"add"}
{"device":"<id>","action":"clear"}
```

`action` is `add` or `clear`; `by` is filled from the parent's account when it
is left out. The row stays pending (`appliedAt` empty) until the child's phone
picks it up, which is visible in the app within a sync:

```
GET /api/collections/strike_commands/records?filter=device="<id>"&sort=-created&perPage=20
```

`appliedAt` set means the child's app has applied it; empty means it is still
waiting for the phone. Rows are never edited or deleted — the list doubles as
the strike history. The current count is `device_state.strikes` (threshold
`strikesToPenalty`, currently 3), the points a full set costs are
`device_state.penaltyPoints`, and `device_state.strikeDay` is the day of the
last strike.

Kid side of the same flow: `strikes` in `GET /api/axo/changes` and

```
POST /api/axo/strikes/applied
Authorization: Bearer axo_…
{"ids":["<commandId>"]}
```

which marks the given commands applied (`{"applied":1}`) so they are not handed
out twice.

### Points

A parent can award or retract points with a reason. Points travel as commands
too: the parent queues a signed `delta` and a `title`, and the child's phone
applies it through its own `adjustPoints` (clamped at zero) and acks it. The kid
app stays the only writer of `device_state`, so an upload never undoes a
parent's point change.

```json
POST /api/collections/point_commands/records
{"device":"<id>","delta":5,"title":"Helped with dishes"}
{"device":"<id>","delta":-3,"title":"Extra game round"}
```

`delta` must not be zero and `title` (the reason) is required; `by` is filled
from the parent's account when omitted. Rows stay pending (`appliedAt` empty)
until the phone applies them; the list doubles as the history:

```
GET /api/collections/point_commands/records?filter=device="<id>"&sort=-created&perPage=20
```

Kid side: `pointCommands` in `GET /api/axo/changes` and

```
POST /api/axo/points/applied
Authorization: Bearer axo_…
{"ids":["<commandId>"]}
```

Each command also creates a `points_added` or `points_removed` push event with
`{title, points (signed delta), by}`.

### Goals (parent-created)

Goals are ordinary `goals` rows; a parent creates, edits or archives them through
the collection REST API. A parent write sets `source: "parent"` (the hook does
this too), and a later upload from the kid app gives the row back to `"kid"`
once its export is newer.

```json
POST /api/collections/goals/records
{"device":"<id>","goalId":"<uuid v4>","title":"Ice cream","cost":50,
 "icon":"gift","source":"parent","archived":false}
```

Edit, remove (archive), or mark redeemed:

```
PATCH /api/collections/goals/records/<recordId>
{"title":"Park trip","cost":80,"source":"parent"}
{"archived":true,"source":"parent"}
{"completedOn":"2026-12-12","source":"parent"}
```

A blank title or a cost below 1 is refused. Each write records `goal_added`,
`goal_updated`, `goal_archived` or (for a newly set `completedOn`)
`goal_redeemed` in `push_events`, and the kid app pulls the changed goal rows
through `GET /api/axo/changes`. The kid app merges `completedOn` for an active
goal while preserving a completion date it already has locally. Marking a goal
redeemed also queues a `point_commands` row with `delta: -cost`, the goal title
as `title`, and `goalId` set; the child's phone applies the deduction on its
next sync (and skips it if that goal was already redeemed locally before the
sync, so a stale parent click cannot charge twice). Points still remain
phone-owned — the server never writes `device_state.points` directly.

### Linking flow

1. `POST /api/axo/link/new` (parent auth) → `{"id","code","url","expiresAt"}`.
2. Show `url` as a QR code.
3. Poll `GET /api/collections/link_codes/records/<id>`; `status` becomes
   `claimed` and `device` points at the new device.
4. Cancel: `DELETE` the link code record.

### Unlink a child (parent)

```
POST /api/axo/link/revoke
Authorization: <parent token>

{"device": "p3sjqczhtaunffz"}
```

`200 OK` → `{"deviceId","deviceName","unlinkedAt"}`. The phone's token stops
working, so its next upload, pull or `GET /api/axo/device/me` answers `401`.
The device's push subscription is removed and its pending `push_events` are
cleared, so a detached phone can no longer receive parent actions; if the same
phone re-links, it registers a fresh subscription. Nothing the child already
sent is deleted: days, tasks, statuses, goals, plays, timers, strikes and points
stay in the family, and the parent app keeps showing the child with `unlinkedAt`
set. A new link code puts the same phone back on the same record (see the
`device` field of the claim above). Unlinking twice is harmless and keeps the
first `unlinkedAt`.

Errors: `404` for a device of another family (it answers exactly like a missing
one).

## Collections

| Collection | Key fields |
| --- | --- |
| `users` (auth) | `email`, `password`, `name` |
| `devices` | `user`, `family`, `name`, `platform`, `appVersion`, `linkedAt`, `unlinkedAt`, `lastUploadAt`, `lastExportAt`, `tokenHash` (hidden) |
| `link_codes` | `user`, `code`, `status` (`pending`/`claimed`/`expired`), `expiresAt`, `device` |
| `device_state` | one per device: `points`, `onboardingComplete`, `strikes`, `strikeDay`, `penaltyPoints`, game limit / completion bonus / streak bonus / day highlight / reminder / mood prefs, `language`, Axo `bond`/`energy`, timer prefs, `gamesPlayed`, `pointsEarned`, `timerMinutes` |
| `tasks` | `device`, `taskId`, `title`, `points`, `icon`, `optional`, `todayOnly`, `weekdays`, `day`, `archived`, `source` (`kid`/`parent`) |
| `task_statuses` | `device`, `day`, `taskId`, `status` (`pending`/`submitted`/`verified`), `title`, `points`, `icon`, `optional`, `updatedBy` |
| `days` | `device`, `day`, `completed`, `total`, `bonus`, `locked`, `highlight` |
| `goals` | `device`, `goalId`, `title`, `cost`, `icon`, `completedOn`, `archived`, `source` (`kid`/`parent`) |
| `game_plays` | `device`, `gameId`, `at` |
| `timer_sessions` | `device`, `sessionId`, `reason`, `targetMillis`, `elapsedMillis`, `startedAt`, `endedAt`, `runningSince`, `status` |
| `strike_commands` | `device`, `action` (`add`/`clear`), `by`, `appliedAt` (empty while pending) |
| `point_commands` | `device`, `delta` (signed, non-zero), `title` (why), `goalId` (set for goal redemption cost), `by`, `appliedAt` (empty while pending) |
| `push_events` | `device`, `kind` (`task_added`/`task_updated`/`task_archived`/`task_verified`/`task_submitted`/`strike_added`/`strike_cleared`/`points_added`/`points_removed`/`goal_added`/`goal_updated`/`goal_archived`/`goal_redeemed`), `taskId`, `title`, `data` (structured payload), `ackedAt` (empty while pending) |
| `push_subscriptions` | one per device: `device`, `token` (FCM), `platform` |
| `badges` | `device`, `badgeId`, `earnedOn` |
| `uploads` | `device`, `exportedAt`, `format`, `appVersion`, `raw` (the file), counts |
| `mcp_keys` | admin-only read keys for the MCP service: `family`, `key` (text; blank auto-generates a 40-char key, kept in this field and hashed into `keyHash` so it is copyable from the dashboard), `keyHash` (sha256, hidden, what `/mcp` compares against), `label`, `enabled` |

All timestamps are UTC; `day` values are the child's local calendar day
(`YYYY-MM-DD`) exactly as the kid app stamps them.

## Read-only agent access (MCP)

The backend serves a read-only MCP server at `/mcp` on its own origin
(`POST`/`GET`/`OPTIONS`), so agents read a family's progress over the Model
Context Protocol. Requests authenticate with a family access key from
`mcp_keys` (the /mcp handler compares the sha256 in `keyHash`) sent as
`Authorization: Bearer <key>` or `?access_token=<key>`; a missing, unknown or
disabled key answers `401`. Keys are created in the PocketBase dashboard and are
admin-only.

The server is read-only by construction: every tool is a GET-style read scoped
to the key's family server-side, and there is no write path. The tools are
`list_children`, `get_child_state`, `get_day_history`, `get_day_details`,
`list_tasks`, `get_goal_history`, `get_game_plays`, `get_timer_sessions`,
`get_badges` and `get_strike_history`. See the README's "Agent access (MCP)"
section for client configuration.

## Dev quick start

```bash
make build
./axo-backend superuser upsert admin@axo.local 'change-me-123456'
./axo-backend serve --http=127.0.0.1:8090
./axo-backend parent:create dad@example.com 'change-me-123456' --name David
./scripts/smoke.sh http://127.0.0.1:8090 admin@axo.local 'change-me-123456'
```
