# Axo parents

The parent companion for the [Axo](../axo) kid app. Sign in, see every linked
child, steer their mandatory and optional tasks, and mark them ready/verified.
Talks to the PocketBase backend in [`../backend`](../backend); the API contract
lives in [`../backend/docs/API.md`](../backend/docs/API.md).

## Run

The backend must be up first (`backend/README.md`). Parent accounts are created
by hand — there is no signup.

```bash
flutter pub get
flutter run                                   # talks to https://parent.axo.dleibovych.com
flutter run --dart-define=AXO_SERVER=https://axo.example.com
```

There is also a web build, which is what `parent.axo.dleibovych.com` serves:

```bash
flutter build web --release --no-web-resources-cdn \
  --dart-define=AXO_SERVER=https://parent.axo.dleibovych.com
```

`build/web` is a static bundle; the backend (`backend/README.md`) serves it from
`/` on the same origin as `/api`, so the browser needs neither a second host nor
CORS. The Docker image builds it automatically. `--no-web-resources-cdn` keeps
CanvasKit in the bundle instead of loading it from gstatic.

`AXO_SERVER` is read once in `lib/config.dart`. For an Android emulator, use
`--dart-define=AXO_SERVER=http://10.0.2.2:8090`. For a real phone on the same
Wi-Fi, point it at the computer's LAN address (`http://192.168.1.20:8090`) and
start the backend with `--http=0.0.0.0:8090 --axoPublicURL=http://192.168.1.20:8090`
so the QR link is reachable from the phone.

## Linking a child

1. Sign in, tap **Link a child**. The app creates a one-use link code and shows
   it as a QR code plus a short code underneath.
2. Scanning the QR opens `https://<server>/link/<CODE>`, which redirects to
   `axo://connect?code=<CODE>&server=<server>`. The kid app claims the code with
   `POST /api/axo/link/claim`, stores the device token it gets back, and from
   then on uploads its export to `POST /api/axo/upload`.
3. The parent app polls the link code and refreshes the child list once it is
   claimed. Codes expire after 10 minutes; cancel deletes the code.

Uploads are idempotent, so the kid app can push the whole backup every time and
the server keeps the full history (days, tasks, statuses, goals, plays, timers,
badges).

## What the screens read and write

| Screen | Data |
| --- | --- |
| Children | `devices`, `device_state` (points, bond), today's `days` row |
| Child | `tasks` (mandatory/optional), `task_statuses` for a day, last 7 `days`, `goals`, `game_plays` + `timer_sessions` for today's activity, `days.highlight` for good things |
| Task editor | creates/updates `tasks` with `source: parent`, archives on delete |
| Points card | queues `point_commands` (signed `delta` + reason) for the kid app to apply; reads their pending/applied history |
| Goals card | creates/edits/archives/marks goals redeemed (`completedOn`) with `source: parent`; the kid app merges them through `/changes` |

Marking a task ready/verified writes `task_statuses` with `updatedBy: parent`;
the kid app picks those changes up through `GET /api/axo/changes`. If the child
has not uploaded a status row for that task yet, the parent app creates one.
Awarding or retracting points with a reason writes a `point_commands` row (the
phone applies the delta and acks it), and creating/editing/archiving/marking a
goal redeemed writes a `goals` row the phone pulls on its next sync; both also
produce push events for the child's notification. Marking a goal redeemed dates
it for today and queues a negative `point_commands` row for its cost, so the
child's phone deducts the points on the next sync (skipping the charge if the
child already redeemed and paid for that goal locally).

## Activity, good things and the focus timer

The kid app uploads games, timer sessions and the day's note within a second of
the event, so the child screen's **Activity** and **Good things** sections are
live: `game_plays` (one row per finished round) and `timer_sessions` (one row
per session, `running` while it runs) are read newest first, and the focused
minutes are summed from `elapsedMillis`. A day is the child's local day: rows
are grouped by `at`, or by `endedAt`/`startedAt` for a session, after both are
converted to local time.

Rows the parent edits are protected from a stale export: the backend keeps
parent edits newer than an upload's `exportedAt`.

## Tests

```bash
flutter analyze
flutter test          # 50 widget/unit tests, all against a fake AxoApi
```

`test/fake_api.dart` implements `AxoApi` in memory, so tests never hit the
network.

## Layout

```
lib/main.dart              signed-in gate
lib/config.dart            AXO_SERVER
lib/models.dart            ChildDevice, AxoTask, TaskStatusRow, DayRecord, LinkCode
lib/api/                   AxoApi interface + PocketBaseAxoApi (SDK, AsyncAuthStore)
lib/screens/               login, children, link_child, child, task_editor
lib/widgets/               task icons, status chips, 7-day history strip
lib/util/                  date helpers, uuid v4
```

## Notes

- App icons live in `assets/icon/`; regenerate the Android, iOS and web sets
  with `dart run flutter_launcher_icons`.
- Session persistence uses the PocketBase SDK's `AsyncAuthStore` over the
  platform keystore (`flutter_secure_storage`, key `pb_auth`) — the same
  treatment the kid app gives its device token; only the language choice stays
  in `shared_preferences`.
- This Flutter (3.50) deprecates `package:flutter/material.dart` in favour of
  `package:material_ui/material_ui.dart`; the app imports the latter.
- The child's mood text is derived from `axoBond`/`axoEnergy` because the export
  has no explicit mood field.
