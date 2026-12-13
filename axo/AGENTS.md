# Axo

Flutter habit tracker for kids. Dart package name is `app` (`package:app/...`), not `axo`. Local-first: SharedPreferences only. The optional parent link (below) is the only network code in the app — never add accounts, analytics, ads, or third-party data collection.

UI copy is in `lib/strings.dart` (`S`), Ukrainian and English. A saved parent choice wins; otherwise the device locale is used when it is `uk` or `en`, and Ukrainian otherwise. `flutter_localizations` follows that locale. Tunables live in `lib/config.dart`. Trust that over README / `docs/play-listing.md` when they disagree.

## Commands

```bash
flutter pub get
dart format .
flutter analyze
flutter test
flutter test --plain-name 'exact test name'
```

No PR CI. `.github/workflows/release.yml` runs only on tag push. Always `analyze` + `test` locally.

## Layout

- `lib/state/habit_store.dart` — domain + persistence orchestration. UI reads it via `HabitScope.of(context)`.
- `lib/data/` — models and repos. `Local*` wrap SharedPreferences callbacks; `InMemory*` are for tests (keep both in sync).
- `lib/widgets/game_card.dart` `miniGameScreen()` — game routing.
- `assets/data/` — seed tasks, spelling words, translations.
- Tests: widget/UI tests in `test/widget_test.dart` (helpers: `testStore()`, `pumpParentSettings()`, `openParentSetting()`); parent-link logic in `test/axo_sync_test.dart` with `FakeBackend` (a `MockClient`).

## Domain

Task flow: pending → `submit` → parent `verify` (awards points) or `reject` (back to pending). Parent gate is `askParent()`. Password is optional: skip at onboarding or turn off in parent settings. `askParent()` succeeds immediately when unset.

Tasks are required unless `optional` (`HabitTask.isMandatory`); calendar completion, pending count, and the all-done bonus count only required tasks scheduled that day. `todayOnly` one-offs do not roll to the next day and stay out of the parent task sheets, but count toward their day. The all-done bonus is awarded at most once per day (`DayHistory.bonusDays`). It is the daily bonus plus a streak bonus (1 point per consecutive full day, capped at `streakBonusMaxPoints`, default 20). Either part can be off or zero. `verify` returns the total (0 if none). Task editor: main screen defaults to a one-off (no days selected), parent settings to every day; saving with no day selected is blocked outside the main screen.

Games: 10 items per round (`AppConfig.roundLength`). Two caps: a global window (`rewardedPlays` in `playLimitMinutes`) and a per-game daily cap. After the daily cap, practice mode (no points). Parent can turn limits off (`gameLimitEnabled`, default on); then play has no stops and always awards points. Award through `tryAwardGamePlay`. New game: id/points in `AppConfig`, catalog entry, screen (follow `GameScaffold` / `GameSetupBody` / `GameRound`), route in `miniGameScreen()`, strings on `S`, tests in `widget_test.dart`.

Badges: `lib/data/badges.dart` holds the catalog and thresholds (`HabitBadge`, `BadgeKind`: tasks, best streak, good things, games, perfect days, points, redeemed goals, active days, timer minutes, good-day streak, perfect weekends, days with Axo). Stats are derived from `DayHistory` (task counts, `bestStreak`, `goodStreak`, highlight count, `activeDays`, `perfectWeekends`, full days) plus `Achievements` (games played, lifetime points earned, timer minutes). `AchievementsRepository` persists earned badge ids → day stamps and those counters. `awardNewBadges()` in the store announces each badge once and returns it for the dialog. Celebration order after a full day: good-thing prompt → completion bonus → badges. Home shows one scrollable row with the current badge per category, ordered by earned tiers then progress (`badgeKindsByAchievement`), grey when nothing is earned yet; the chevron opens `BadgesScreen` with every tier.

Good things: "something good that happened" notes live in `DayHistory.highlights` (keyed by day stamp, max `dayHighlightMaxLength`). `recordGoodThing()` (in `day_highlight_dialog.dart`) opens the dialog for today with the existing note prefilled, saves it, then awards badges. The home screen has a `GoodThingButton` under the required tasks so the note can be written before every task is done, and a `GoodThingsCard` under the mascot opens `GoodThingsScreen` — every note, newest first, with weekday + date.

Backup format 2, `app: axo`. Export writes every day the phone holds under `data.taskDays`, so a past day keeps its own statuses; import merges days instead of replacing them (`HabitStore.mergedDays`): a day the file does not know stays, and a task both sides know keeps the higher status, the same rule a refresh uses. A plain replace erased finished days when the file came from an older phone or an app version without `taskDays`, which is why import never deletes a day anymore. Never export the parent password; import keeps the existing password. Newer format throws. Timer history and the parent enable flag ride along in `data.timer`. Badge ids and the games counter ride along as `data.achievements`. Evening reminder prefs ride along as `eveningReminderEnabled` / `Hour` / `Minute`. Streak bonus prefs ride along as `streakBonusEnabled` / `streakBonusMaxPoints`. The day-highlight prompt can be turned off with `dayHighlightEnabled`. Language rides along as `language` (`uk` or `en`); if the field is missing, import keeps the current language.

Timer: FAB on home (parent can hide it). Duration + optional reason, counts up, pause/resume/abandon, screen stays on. History is in parent settings. While running, a persistent OS notification is shown (id `ReminderId.timer`) backed by an Android `mediaPlayback` foreground service (keeps music + countdown alive in background); the one-off done alarm replaces it (+3s buffer so in-app completion cancels first). The service notification has a mute action that toggles timer music. Onboarding ends with an explain dialog, then a permission request.

Reminders are local-only (no push server). Evening leftovers ping required pending+submitted tasks; parent-gated time defaults to 21:00. Android/iOS only — web cannot schedule notifications. Inject `ReminderScheduler`; tests use `InMemoryReminderScheduler`.

## Parent link

Opt-in and off by default. A parent shows a QR in the parent companion app; the page redirects to `axo://connect?code=…&server=…`, which the app registers on Android (intent filter) and iOS (`CFBundleURLTypes`). `AxoLinkRequest.tryParse` also accepts `https://<server>/link/<CODE>` and a bare typed code. A bare code is enough to link: `connectDevice()` falls back to the stored server, then to `AppConfig.defaultServer` (`--dart-define=AXO_SERVER=…` overrides it), and the claim response's `server` corrects the guess. `HabitStore.offerConnect()` only parks the request; the child confirms in a dialog in `main.dart` before `connectDevice()` claims it.

Parent settings also has its own scanner (`lib/screens/link_scan_screen.dart`, key `sync-scan`), so linking does not depend on the deep link surviving the browser: it reads the same QR text, shows the code and server host, then claims through the same `connectDevice()`. The camera lives in `LinkQrCamera` (`mobile_scanner`) and is injected, so tests pass a fake and never start the platform camera. Frames are read and dropped; only the code and host are kept.

After a successful claim the device token lives in the platform keystore via `SecureTokenVault`, never in preferences; `AxoSyncSnapshot` in preferences holds server, device id/name and timestamps. Linking immediately sends the first export.

`syncNow()` pulls `GET /api/axo/changes?since=lastSyncedAt`, applies the parent's tasks (create/update, `archived` removes) and today's statuses (merged upwards only: verified over completed, completed over none), then uploads the unmodified format-2 export. Status rows carry `updatedBy`: the server marks a normal upload `kid` and a parent restore `parent`, and `_applyRemoteStatuses` skips `kid` rows because they are the phone's own echo. Without that skip the next pull would raise a task the child had just sent back to pending. Never upload a stored export without pulling first — a stale export can undo a parent verification. A sync never blocks the app: `syncNow` runs its download-merge-upload pass with the UI live, and feedback stays at the snackbar level — nothing modal covers the screen while it merges. A sync that fails stays silent: `syncFailure` is set for the pairing screen only, and no snackbar or error text is shown for a refresh that did not work out. Local changes upload on their own: `submit`/`verify`/`reject`, task and goal edits, points and strikes call `_scheduleUpload()`, which debounces 300 ms (`HabitStore.defaultSyncDebounce`) and then does an upload-only pass (`_flushUpload`, no pull). Uploads are skipped when the export payload is unchanged — `AxoSyncSnapshot.lastUploadHash` fingerprints the `data` block, ignoring `exportedAt`. No timer is armed while unlinked, so a store that is not linked never schedules work. There is no background or scheduled sync: on cold start and on resume, and only when the last sync is older than 5 minutes. The child can also pull the home screen down to refresh: `HomeScreen` wraps its `CustomScrollView` in a `RefreshIndicator` (key `home-refresh`), whose `_refresh` runs `syncNow()` on a linked phone and only `ensureToday()` when nothing is paired. Pulling is just another sync, so a failed pull stays quiet; do not add a snackbar or spinner of your own. Unlinking forgets the token locally and leaves the server history.

Contract: `../backend/docs/API.md`. Privacy copy (`S.privacyBody`, `docs/privacy.md`, `docs/play-listing.md`, README) must keep saying that data leaves the phone only while a parent link is active, and only to the parent's own server.

## UI / assets

A parent can verify days that are already over, and a refresh then finishes them. `_applyRemoteStatuses` awards the task points, runs `_maybeAwardCompletionBonus` for that day and pushes a `CompletedDayBonus` onto `store.pendingDayBonuses`; the app (`_offerDayBonuses` in main.dart) shows the usual completion dialog once per day, naming it via `S.completionBonusDay`, and calls `dismissDayBonus`. Points are already in `totalPoints` when the dialog shows, and `history.bonusOn` keeps a second refresh from awarding again. Past days never take a send-back from the parent — only `verified`. Statuses merge by `TaskStatus.index`: a parent's row raises a task and never lowers it, so a send-back no longer takes a completed task back on the phone, and a late `completed` cannot undo a `verified`. Rows authored by the phone (`updatedBy == 'kid'`) are skipped instead, so the child's own undo (`unsubmit`, or `resetToday`) sticks through the next pull. Because a parent demotion is still deliberate, do not add one without asking.

Strikes are the one thing the parent app may change: a parent writes a `strike_commands` row (add/clear), the kid app applies it in `_applyStrikeCommands` through `addStrike`/`clearStrikes` so penalty points and Axo's reaction stay identical, remembers the id in `StrikeSnapshot.appliedCommands` so a lost ack cannot apply it twice, then acks via `POST /api/axo/strikes/applied`. Never write `device_state.strikes` from the server — the kid app owns that row. A linked app also polls `/api/axo/changes` every `HabitStore.syncPollInterval` (5 min) while in the foreground, so a strike lands without a restart.

Parent actions can also reach the phone as push notifications while it is closed. Server-side: the backend writes a `push_events` row for every parent-authored task/status/strike REST write (request hooks; the kid's `/upload` and a restore save directly, so they never notify) and fires a **data-only** FCM message to the device's `push_subscriptions` token when credentials are configured (`--axoFcmCredentials` / `AXO_FCM_CREDENTIALS`). The durable row is the reliability net: it appears in `/changes.events` until acked via `POST /api/axo/events/applied`, exactly like a strike, so a missed push is still delivered by the next pull. Kid side: `FirebasePushMessaging` (behind `PushMessaging`, injected fake in tests) registers the token with `registerPushToken` after linking; a failed registration is retried a few times with a backoff, and the token is only remembered once the server accepted it. Foreground messages become in-app snackbars through `receiveParentEvent`; the top-level `firebaseMessagingBackgroundHandler` (real device only) persists the event id into the `LocalParentEventsRepository` ledger and shows an OS notification with `reminders.showNow`, after re-checking the stored link. The ledger in `seenParentEvents` is what stops a push and the pull from showing the same event twice, and `receiveParentEvent` drops anything that arrives after the phone was unlinked. Unlinking cuts push both ways: the backend removes the device's `push_subscriptions` and pending `push_events` on revoke (so a detached phone cannot keep receiving), and the phone drops events in flight when it is no longer linked. Android only for now — iOS needs `GoogleService-Info.plist` + APNs before FCM works there. The Android build needs `android/app/google-services.json` (committed; contains no secrets).

Every event the parent app shows is uploaded as soon as it happens: `_scheduleUpload()` (debounced ~300 ms, hash-deduped) is called from `tryAwardGamePlay` for games, `saveDayHighlight` for good things, and all five timer transitions (start/pause/resume/abandon/complete). A new user-visible action that changes `gamePlays`, `history.highlights` or `timer` must call `_scheduleUpload()` too, or the parent app lags until the next sync.

Parent settings (`lib/screens/parent_settings_screen.dart`) are grouped by `_GroupHeader` captions — tasks and goals, points, day and screens, sync, app — each with a `Key('settings-group-…')`. Keep new tiles inside the matching block and keep the tile keys; tests scroll to them by key.

Interactive widgets used in tests need stable `Key`s (see existing `Key('settings-…')`, `Key('game-$id')`). Home widget tests set a tall `tester.view.physicalSize`.

`TaskTile` (`lib/widgets/task_tile.dart`) is a fixed 128px-tall card: a 48px status mark and the title (max 2 lines) at the top, the `+N очки` / status line at the bottom-left, and the action at the bottom-right. `TaskTile.height` is fixed, so a two-line title ellipsizes instead of growing the card; the test `task tile keeps its fixed height even for a long title` measures it.

Spelling/translation prompts use Material icons via `PictureIcons`, not emoji (Nunito has no color-emoji glyphs). Every `emoji` in `assets/data/spelling_words.json` and `translations.json` must be in that map — covered by the test `every spelling and translation picture has an icon`.

## Release

Version is `pubspec.yaml` (`1.2.4+10`). Tag push builds APK, AAB, and GitHub Pages at `/{repo}/` (`--base-href`, plus `build/web/.nojekyll`). Android signing: local `android/key.properties` (see `key.properties.example`); do not commit keystore or `key.properties`. Icons: `dart run flutter_launcher_icons`.
