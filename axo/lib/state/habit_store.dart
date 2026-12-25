import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../config.dart';
import '../data/achievements.dart';
import '../data/app_language.dart';
import '../data/axo_api.dart';
import '../data/axo_link_request.dart';
import '../data/axo_mood.dart';
import '../data/axo_state.dart';
import '../data/axo_sync_repository.dart';
import '../data/backup.dart';
import '../data/badges.dart';
import '../data/completion_bonus.dart';
import '../data/day_highlight_settings.dart';
import '../data/day_history_repository.dart';
import '../data/game_limit.dart';
import '../data/game_plays.dart';
import '../data/game_recents.dart';
import '../data/goal_repository.dart';
import '../data/language_repository.dart';
import '../data/models.dart';
import '../data/mood_nudges.dart';
import '../data/onboarding_flags.dart';
import '../data/parent_auth.dart';
import '../data/parent_event.dart';
import '../data/parent_events_repository.dart';
import '../data/parent_notifications.dart';
import '../data/point_commands_repository.dart';
import '../data/points_repository.dart';
import '../data/previous_day_lock_settings.dart';
import '../data/reminder_settings.dart';
import '../data/reminders.dart';
import '../data/strikes_repository.dart';
import '../data/sync_platform.dart';
import '../data/task_repository.dart';
import '../data/timer_repository.dart';
import '../data/today.dart';
import '../strings.dart';

/// A day that became fully verified on the parent's side, with the points the
/// completion bonus awarded for it.
class CompletedDayBonus {
  const CompletedDayBonus({
    required this.day,
    required this.points,
    this.streakPoints = 0,
  });

  /// `YYYY-MM-DD` of the day that got verified.
  final String day;

  /// Bonus plus streak points, exactly what the live dialog would show.
  final int points;
  final int streakPoints;
}

class HabitStore extends ChangeNotifier {
  HabitStore({
    required this.pointsRepo,
    required this.taskRepo,
    required this.parentAuth,
    required this.gamePlays,
    required this.goalRepo,
    required this.historyRepo,
    OnboardingFlags? onboardingFlags,
    StrikesRepository? strikesRepo,
    PointCommandsRepository? pointCommandsRepo,
    AxoRepository? axoRepo,
    GameLimitRepository? gameLimitRepo,
    CompletionBonusRepository? completionBonusRepo,
    DayHighlightSettingsRepository? dayHighlightSettingsRepo,
    PreviousDayLockSettingsRepository? previousDayLockSettingsRepo,
    GameRecentsRepository? gameRecents,
    AchievementsRepository? achievementsRepo,
    TimerRepository? timerRepo,
    ReminderSettingsRepository? reminderSettingsRepo,
    ReminderScheduler? reminders,
    LanguageRepository? languageRepo,
    AxoSyncRepository? syncRepo,
    ParentEventsRepository? parentEventsRepo,
    AxoApi Function(Uri server)? apiFactory,
    Duration? syncDebounce,
    Locale? deviceLocale,
    this.celebrateFor = const Duration(seconds: 3),
    DateTime Function()? now,
    this.reloadStorage,
  }) : onboardingFlags = onboardingFlags ?? InMemoryOnboardingFlags(),
       strikesRepo = strikesRepo ?? InMemoryStrikesRepository(),
       pointCommandsRepo =
           pointCommandsRepo ?? InMemoryPointCommandsRepository(),
       axoRepo = axoRepo ?? InMemoryAxoRepository(),
       gameLimitRepo = gameLimitRepo ?? InMemoryGameLimitRepository(),
       completionBonusRepo =
           completionBonusRepo ?? InMemoryCompletionBonusRepository(),
       dayHighlightSettingsRepo =
           dayHighlightSettingsRepo ?? InMemoryDayHighlightSettingsRepository(),
       previousDayLockSettingsRepo =
           previousDayLockSettingsRepo ??
           InMemoryPreviousDayLockSettingsRepository(),
       gameRecents = gameRecents ?? InMemoryGameRecentsRepository(),
       achievementsRepo = achievementsRepo ?? InMemoryAchievementsRepository(),
       timerRepo = timerRepo ?? InMemoryTimerRepository(),
       reminderSettingsRepo =
           reminderSettingsRepo ?? InMemoryReminderSettingsRepository(),
       reminders = reminders ?? NoopReminderScheduler(),
       languageRepo = languageRepo ?? InMemoryLanguageRepository(),
       syncRepo = syncRepo ?? InMemoryAxoSyncRepository(),
       parentEventsRepo = parentEventsRepo ?? InMemoryParentEventsRepository(),
       apiFactory = apiFactory ?? ((server) => AxoApi(server: server)),
       syncDebounce = syncDebounce ?? defaultSyncDebounce,
       deviceLocale = deviceLocale ?? const Locale('uk'),
       now = now ?? DateTime.now,
       _watchClock = now == null;

  final PointsRepository pointsRepo;
  final TaskRepository taskRepo;
  final ParentAuth parentAuth;
  final GamePlaysRepository gamePlays;
  final GoalRepository goalRepo;
  final DayHistoryRepository historyRepo;
  final OnboardingFlags onboardingFlags;
  final StrikesRepository strikesRepo;
  final PointCommandsRepository pointCommandsRepo;
  final AxoRepository axoRepo;
  final GameLimitRepository gameLimitRepo;
  final CompletionBonusRepository completionBonusRepo;
  final DayHighlightSettingsRepository dayHighlightSettingsRepo;
  final PreviousDayLockSettingsRepository previousDayLockSettingsRepo;
  final GameRecentsRepository gameRecents;
  final AchievementsRepository achievementsRepo;
  final TimerRepository timerRepo;
  final ReminderSettingsRepository reminderSettingsRepo;
  final ReminderScheduler reminders;
  final LanguageRepository languageRepo;
  final AxoSyncRepository syncRepo;
  final ParentEventsRepository parentEventsRepo;

  /// Refreshes the backing storage before re-reading the parent-events ledger,
  /// so a write from the FCM background isolate — which has its own
  /// SharedPreferences cache — is seen by the main isolate. Wired to
  /// `prefs.reload()` in production; null in tests.
  final Future<void> Function()? reloadStorage;

  final AxoApi Function(Uri server) apiFactory;

  /// Called right after the phone links, whichever UI path claimed the code
  /// (deep-link dialog, the settings scanner, or the pairing sheet), so the
  /// app can register its push token. Set by the app shell, which owns the FCM
  /// transport.
  Future<void> Function()? onLinked;

  /// Quiet time after a local change before it is uploaded: rapid taps on
  /// several tasks collapse into one request.
  static const defaultSyncDebounce = Duration(milliseconds: 300);
  final Duration syncDebounce;

  Locale deviceLocale;
  final Duration celebrateFor;
  final DateTime Function() now;
  final bool _watchClock;

  String? _loadedDay;
  Future<void>? _ensureTodayFuture;
  Timer? _dayTimer;
  Timer? _uploadTimer;
  Timer? _syncPollTimer;
  Timer? _pullTimer;
  bool _uploadQueued = false;

  int totalPoints = 0;
  List<HabitTask> tasks = const [];
  Map<String, TaskSnapshot> days = const {};
  List<RewardGoal> goals = const [];
  bool ready = false;
  bool celebrating = false;
  String? parentPassword;
  bool onboardingComplete = false;
  GamePlaysSnapshot plays = const GamePlaysSnapshot();
  List<String> recentGameIds = const [];
  DayHistory history = const DayHistory();
  Achievements achievements = const Achievements();
  AxoState axo = const AxoState();
  bool appInForeground = true;
  int strikes = 0;
  String? strikeDay;
  int penaltyPoints = AppConfig.defaultPenaltyPoints;

  /// Parent strike commands already applied here (oldest first), kept so a
  /// failed ack cannot apply the same strike twice.
  List<String> appliedStrikeCommands = [];

  /// Parent point commands already applied here (oldest first), for the same
  /// lost-ack protection.
  List<String> appliedPointCommands = [];
  bool gameLimitEnabled = AppConfig.defaultGameLimitEnabled;
  int rewardedPlays = AppConfig.rewardedPlays;
  int playLimitMinutes = AppConfig.playLimitMinutes;
  bool completionBonusEnabled = AppConfig.defaultCompletionBonusEnabled;
  int completionBonusPoints = AppConfig.defaultCompletionBonusPoints;
  bool streakBonusEnabled = AppConfig.defaultStreakBonusEnabled;
  int streakBonusMaxPoints = AppConfig.defaultStreakBonusMaxPoints;
  bool dayHighlightEnabled = AppConfig.defaultDayHighlightEnabled;
  bool autoLockPreviousDaysEnabled =
      AppConfig.defaultAutoLockPreviousDaysEnabled;

  /// Streak points included in the bonus returned by the latest [verify].
  int lastStreakBonus = 0;

  /// Day that just became fully complete on the latest [verify], if a
  /// highlight has not already been asked for that completion.
  String? pendingHighlightDay;
  bool timerEnabled = AppConfig.defaultTimerEnabled;
  bool timerMusicMuted = AppConfig.defaultTimerMusicMuted;
  TimerSession? activeTimer;
  List<TimerSession> timerHistory = const [];
  bool eveningReminderEnabled = AppConfig.defaultEveningReminderEnabled;
  int eveningReminderHour = AppConfig.defaultEveningReminderHour;
  int eveningReminderMinute = AppConfig.defaultEveningReminderMinute;
  bool moodNudgesEnabled = AppConfig.defaultMoodNudgesEnabled;
  bool missesYouEnabled = AppConfig.defaultMissesYouEnabled;
  String? lastProudDay;
  String? lastMissesDay;
  AppLanguage language = AppLanguage.uk;
  bool languageChosen = false;

  /// Where this phone stands with the parent backend.
  AxoSyncSnapshot sync = const AxoSyncSnapshot();

  /// Link request from a deep link, waiting for the child to confirm.
  AxoLinkRequest? pendingConnect;
  bool syncing = false;
  AxoSyncFailure? syncFailure;

  /// Completed days the parent verified while the child was not looking. Each
  /// one gets the usual completion dialog, naming the day.
  final List<CompletedDayBonus> pendingDayBonuses = [];

  int lastAppliedTasks = 0;
  int lastAppliedStatuses = 0;
  int lastAppliedGoals = 0;
  int lastAppliedStrikes = 0;
  int lastAppliedPoints = 0;
  int lastAppliedEvents = 0;

  /// Parent events waiting for the app to surface (in-app banner when the app
  /// is in the foreground, where `notification` push cannot be relied on).
  final List<ParentEvent> pendingParentEvents = [];

  /// Parent event ids already shown here — by the FCM handler or a previous
  /// pull — so a lost ack cannot show the same event twice, and a push does
  /// not double up with the pull. Oldest first.
  List<String> seenParentEvents = [];

  /// A parent event notification arrived while the app was closed, so the
  /// next resume should pull changes right away. Set by the FCM background
  /// handler (persisted) and by [receiveParentEvent] in the background; a
  /// successful [syncNow] clears it.
  bool _pendingResumeSync = false;

  /// Whether a resume should sync without waiting for the freshness gate:
  /// either the last sync is old, or a parent event was notified while the
  /// app was closed and has not been pulled yet.
  bool get shouldSyncOnResume => !syncIsFresh || syncPendingOnResume;

  /// Set while the app was closed by the FCM background handler or a pull;
  /// true until the next successful sync.
  bool get syncPendingOnResume => _pendingResumeSync;

  /// Removes a shown bonus dialog; the points are already in [totalPoints].
  void dismissDayBonus(CompletedDayBonus bonus) {
    if (!pendingDayBonuses.remove(bonus)) return;
    notifyListeners();
  }

  Duration get playLimitWindow => Duration(minutes: playLimitMinutes);

  bool get canStrike => strikes < AppConfig.strikesToPenalty;

  bool get needsOnboarding => !onboardingComplete;

  bool get hasParentPassword =>
      parentPassword != null && parentPassword!.isNotEmpty;

  bool checkPassword(String value) =>
      hasParentPassword && value.trim() == parentPassword;

  int get pendingCount =>
      todayDailyTasks.where((task) => task.isPending).length;
  int get waitingCount =>
      todayDailyTasks.where((task) => task.isSubmitted).length;
  int get verifiedCount =>
      todayDailyTasks.where((task) => task.isVerified).length;
  int get todayEarnedPoints => todayDailyTasks
      .where((task) => task.isVerified)
      .fold(0, (sum, task) => sum + task.points);
  int get todayPossiblePoints =>
      todayDailyTasks.fold(0, (sum, task) => sum + task.points);
  int get extraEarnedPoints => extraTasks
      .where((task) => task.isVerified)
      .fold(0, (sum, task) => sum + task.points);
  int get extraPossiblePoints =>
      extraTasks.fold(0, (sum, task) => sum + task.points);

  /// Required tasks the child sees today — recurring tasks only on their
  /// days, one-offs always.
  List<HabitTask> get todayDailyTasks {
    _kickDayRoll();
    return [
      for (final task in tasks)
        if (task.isMandatory && task.showsOn(now())) task,
    ];
  }

  /// Recurring mandatory tasks, used for editing and reordering. One-offs
  /// for today are managed from the home screen instead.
  List<HabitTask> get dailyTasks => [
    for (final task in tasks)
      if (task.isMandatory && !task.todayOnly) task,
  ];
  List<HabitTask> get dailyOptionalTasks => [
    for (final task in tasks)
      if (task.optional && !task.todayOnly) task,
  ];
  List<HabitTask> get extraTasks {
    _kickDayRoll();
    return [
      for (final task in tasks)
        if (task.optional && task.showsOn(now())) task,
    ];
  }

  List<RewardGoal> get activeGoals => [
    for (final goal in goals)
      if (!goal.isCompleted) goal,
  ];
  List<RewardGoal> get completedGoals {
    final done = [
      for (final goal in goals)
        if (goal.isCompleted) goal,
    ];
    done.sort((a, b) => b.completedOn!.compareTo(a.completedOn!));
    return done;
  }

  Future<void> load() async {
    reminders.onTimerAction = _handleTimerAction;
    await _loadLanguage();
    totalPoints = await pointsRepo.fetchTotal();
    final todayLoad = await taskRepo.loadToday();
    days = Map.of(todayLoad.days);
    tasks = todayLoad.current.tasks;
    _loadedDay = todayLoad.current.day;
    final rolledOver =
        todayLoad.previous != null &&
        todayLoad.previous!.day.compareTo(todayStamp(now())) < 0;
    goals = await goalRepo.load();
    parentPassword = await parentAuth.read();
    onboardingComplete = await onboardingFlags.isComplete();
    if (!onboardingComplete &&
        parentPassword != null &&
        parentPassword!.isNotEmpty) {
      onboardingComplete = true;
      await onboardingFlags.markComplete();
    }
    plays = await gamePlays.load();
    recentGameIds = await gameRecents.load();
    history = await historyRepo.load();
    achievements = await achievementsRepo.load();
    axo = (await axoRepo.load()).startingDay(todayStamp(now()));
    await axoRepo.save(axo);
    await _loadStrikes();
    await _loadPointCommands();
    await _loadGameLimit();
    await _loadCompletionBonus();
    await _loadDayHighlightSettings();
    await _loadPreviousDayLockSettings();
    await _loadTimer();
    await _loadReminderSettings();
    await _loadSync();
    await _loadParentEvents();
    await _prunePlays();
    for (final snapshot in days.values) {
      history = history.withDay(
        DayProgress.fromTasks(snapshot.day, snapshot.tasks),
      );
    }
    // The app was closed across midnight: the days that became previous
    // while it was away lock now, like a live rollover would have locked them.
    if (rolledOver && autoLockPreviousDaysEnabled) {
      _applyLockedPreviousDays(fromDay: todayLoad.previous!.day);
    }
    await historyRepo.save(history);
    await _ensureActivated();
    await _syncTodayHistory();
    ready = true;
    _armDayTimer();
    await syncReminders();
    notifyListeners();
  }

  Future<void> ensureToday() {
    if (!ready) return Future.value();
    final today = todayStamp(now());
    if (_loadedDay == today) return Future.value();
    return _ensureTodayFuture ??= _rollToToday(today).whenComplete(() {
      _ensureTodayFuture = null;
    });
  }

  void _kickDayRoll() {
    if (!ready) return;
    if (_loadedDay == todayStamp(now())) return;
    ensureToday();
  }

  Future<void> _rollToToday(String today) async {
    final previousDay = _loadedDay;
    if (previousDay != null && previousDay != today) {
      final previous = TaskSnapshot(day: previousDay, tasks: tasks);
      days = {...days, previous.day: previous};
      await taskRepo.save(previous);
    }
    final todayLoad = await taskRepo.loadToday();
    days = Map.of(todayLoad.days);
    tasks = todayLoad.current.tasks;
    _loadedDay = todayLoad.current.day;
    for (final snapshot in days.values) {
      history = history.withDay(
        DayProgress.fromTasks(snapshot.day, snapshot.tasks),
      );
    }
    final autoLocked = autoLockPreviousDaysEnabled && previousDay != null
        ? _applyLockedPreviousDays(fromDay: previousDay)
        : 0;
    axo = (await axoRepo.load()).startingDay(today);
    await axoRepo.save(axo);
    await historyRepo.save(history);
    await _loadStrikes();
    await _syncTodayHistory();
    _armDayTimer();
    await syncReminders();
    if (autoLocked > 0) _scheduleUpload();
    notifyListeners();
  }

  Future<void> resetToday() async {
    await ensureToday();
    final today = todayStamp(now());
    tasks = pendingRecurring(tasks);
    await _persist();
    history = history
        .copyWith(
          bonusDays: [
            for (final day in history.bonusDays)
              if (day != today) day,
          ],
        )
        .withoutHighlight(today);
    await _syncTodayHistory();
    plays = GamePlaysSnapshot(
      rounds: [
        for (final play in plays.rounds)
          if (todayStamp(play.at.toLocal()) != today) play,
      ],
    );
    await gamePlays.save(plays);
    if (strikes >= AppConfig.strikesToPenalty) {
      strikes = 0;
      await _persistStrikes();
    }
    axo = axo.resetDay(today);
    await axoRepo.save(axo);
    celebrating = false;
    await syncReminders();
    notifyListeners();
    _scheduleUpload();
  }

  void _armDayTimer() {
    if (!_watchClock) return;
    _dayTimer?.cancel();
    final current = now();
    final next = DateTime(current.year, current.month, current.day + 1);
    _dayTimer = Timer(next.difference(current), () {
      ensureToday();
      _armDayTimer();
    });
  }

  Future<void> setParentPassword(String value) async {
    parentPassword = value.trim();
    await parentAuth.write(parentPassword!);
    notifyListeners();
  }

  Future<void> completeOnboarding({
    required String password,
    required int startingPoints,
    RewardGoal? goal,
  }) async {
    totalPoints = await pointsRepo.setTotal(startingPoints);
    parentPassword = password.trim();
    await parentAuth.write(parentPassword!);
    if (goal != null) {
      goals = [...goals, goal];
      await _persistGoals();
    }
    onboardingComplete = true;
    await onboardingFlags.markComplete();
    await _ensureActivated();
    await _syncTodayHistory();
    notifyListeners();
  }

  Future<int> adjustPoints(int delta) async {
    if (delta == 0) return 0;
    final next = totalPoints + delta;
    final clamped = next < 0 ? 0 : next;
    final applied = clamped - totalPoints;
    if (applied == 0) return 0;
    totalPoints = await pointsRepo.setTotal(clamped);
    notifyListeners();
    _scheduleUpload();
    return applied;
  }

  Future<({int applied, bool penaltyHit})> addStrike() async {
    if (!canStrike) return (applied: 0, penaltyHit: false);
    final next = strikes + 1;
    final today = todayStamp(now());
    if (next < AppConfig.strikesToPenalty) {
      strikes = next;
      strikeDay = today;
      await _persistStrikes();
      await _recordAxo(AxoAction.strike);
      notifyListeners();
      _scheduleUpload();
      return (applied: 0, penaltyHit: false);
    }
    final applied = await adjustPoints(-penaltyPoints);
    strikes = AppConfig.strikesToPenalty;
    strikeDay = today;
    await _persistStrikes();
    await _recordAxo(AxoAction.strike);
    notifyListeners();
    _scheduleUpload();
    return (applied: applied, penaltyHit: true);
  }

  Future<void> clearStrikes() async {
    if (strikes == 0) return;
    strikes = 0;
    await _persistStrikes();
    notifyListeners();
    _scheduleUpload();
  }

  Future<void> setPenaltyPoints(int amount) async {
    if (amount < 1) return;
    penaltyPoints = amount;
    await _persistStrikes();
    notifyListeners();
  }

  Future<void> setCompletionBonus({
    bool? enabled,
    int? points,
    bool? streakEnabled,
    int? streakMaxPoints,
  }) async {
    if (points != null && points < 1) return;
    if (streakMaxPoints != null && streakMaxPoints < 1) return;
    var changed = false;
    if (enabled != null && enabled != completionBonusEnabled) {
      completionBonusEnabled = enabled;
      changed = true;
    }
    if (points != null && points != completionBonusPoints) {
      completionBonusPoints = points;
      changed = true;
    }
    if (streakEnabled != null && streakEnabled != streakBonusEnabled) {
      streakBonusEnabled = streakEnabled;
      changed = true;
    }
    if (streakMaxPoints != null && streakMaxPoints != streakBonusMaxPoints) {
      streakBonusMaxPoints = streakMaxPoints;
      changed = true;
    }
    if (!changed) return;
    await _persistCompletionBonus();
    notifyListeners();
  }

  Future<void> setDayHighlightEnabled(bool enabled) async {
    if (enabled == dayHighlightEnabled) return;
    dayHighlightEnabled = enabled;
    await dayHighlightSettingsRepo.save(
      DayHighlightSettingsSnapshot(enabled: dayHighlightEnabled),
    );
    notifyListeners();
  }

  Future<void> setAutoLockPreviousDaysEnabled(bool enabled) async {
    if (enabled == autoLockPreviousDaysEnabled) return;
    autoLockPreviousDaysEnabled = enabled;
    await previousDayLockSettingsRepo.save(
      PreviousDayLockSettingsSnapshot(enabled: autoLockPreviousDaysEnabled),
    );
    notifyListeners();
    _scheduleUpload();
  }

  Future<void> setGameLimit({
    bool? enabled,
    int? rounds,
    int? restMinutes,
  }) async {
    if (rounds != null && rounds < 1) return;
    if (restMinutes != null && restMinutes < 1) return;
    var changed = false;
    if (enabled != null && enabled != gameLimitEnabled) {
      gameLimitEnabled = enabled;
      changed = true;
    }
    if (rounds != null && rounds != rewardedPlays) {
      rewardedPlays = rounds;
      changed = true;
    }
    if (restMinutes != null && restMinutes != playLimitMinutes) {
      playLimitMinutes = restMinutes;
      changed = true;
    }
    if (!changed) return;
    await _persistGameLimit();
    await _prunePlays();
    notifyListeners();
  }

  Future<void> _loadPointCommands() async {
    final snapshot = await pointCommandsRepo.load();
    appliedPointCommands = snapshot.appliedCommands;
  }

  Future<void> _persistPointCommands() {
    return pointCommandsRepo.save(
      PointCommandsSnapshot(appliedCommands: appliedPointCommands),
    );
  }

  Future<void> _loadStrikes() async {
    final snapshot = await strikesRepo.load();
    penaltyPoints = snapshot.penaltyPoints;
    appliedStrikeCommands = snapshot.appliedCommands;
    final today = todayStamp(now());
    if (snapshot.count > 0 && snapshot.day != null && snapshot.day != today) {
      strikes = 0;
      strikeDay = snapshot.day;
      await _persistStrikes();
      return;
    }
    strikes = snapshot.count;
    strikeDay = snapshot.day;
  }

  Future<void> _persistStrikes() {
    return strikesRepo.save(
      StrikeSnapshot(
        count: strikes,
        day: strikeDay,
        penaltyPoints: penaltyPoints,
        appliedCommands: appliedStrikeCommands,
      ),
    );
  }

  Future<void> _loadGameLimit() async {
    final snapshot = await gameLimitRepo.load();
    gameLimitEnabled = snapshot.enabled;
    rewardedPlays = snapshot.rewardedPlays < 1
        ? AppConfig.rewardedPlays
        : snapshot.rewardedPlays;
    playLimitMinutes = snapshot.playLimitMinutes < 1
        ? AppConfig.playLimitMinutes
        : snapshot.playLimitMinutes;
  }

  Future<void> _persistGameLimit() {
    return gameLimitRepo.save(
      GameLimitSnapshot(
        enabled: gameLimitEnabled,
        rewardedPlays: rewardedPlays,
        playLimitMinutes: playLimitMinutes,
      ),
    );
  }

  Duration get timerElapsed {
    final active = activeTimer;
    if (active == null) return Duration.zero;
    return active.elapsedAt(now());
  }

  bool get timerFinished {
    final active = activeTimer;
    if (active == null) return false;
    return active.isFinishedAt(now());
  }

  Future<void> setTimerEnabled(bool enabled) async {
    if (enabled == timerEnabled) return;
    timerEnabled = enabled;
    await _persistTimer();
    notifyListeners();
  }

  Future<void> setTimerMusicMuted(bool muted) async {
    if (muted == timerMusicMuted) return;
    timerMusicMuted = muted;
    await _persistTimer();
    await _syncTimerReminder();
    notifyListeners();
  }

  Future<void> startTimer({
    required Duration duration,
    String reason = '',
  }) async {
    if (activeTimer != null) return;
    if (duration < const Duration(seconds: 1)) return;
    final stamp = now().toIso8601String();
    activeTimer = TimerSession(
      id: now().millisecondsSinceEpoch.toString(),
      reason: reason.trim(),
      targetMillis: duration.inMilliseconds,
      startedAt: stamp,
      runningSince: stamp,
    );
    await _persistTimer();
    await reminders.requestPermission();
    await _syncTimerReminder();
    notifyListeners();
    _scheduleUpload();
  }

  Future<void> pauseTimer() async {
    final active = activeTimer;
    if (active == null || !active.isRunning) return;
    activeTimer = active.copyWith(
      elapsedMillis: active.elapsedMillisAt(now()),
      status: TimerStatus.paused,
      clearRunningSince: true,
    );
    await _persistTimer();
    await _syncTimerReminder();
    notifyListeners();
    _scheduleUpload();
  }

  Future<void> resumeTimer() async {
    final active = activeTimer;
    if (active == null || active.status != TimerStatus.paused) return;
    if (active.isFinishedAt(now())) {
      await completeTimer();
      return;
    }
    activeTimer = active.copyWith(
      status: TimerStatus.running,
      runningSince: now().toIso8601String(),
    );
    await _persistTimer();
    await _syncTimerReminder();
    notifyListeners();
    _scheduleUpload();
  }

  Future<void> abandonTimer() async {
    final active = activeTimer;
    if (active == null || !active.isOpen) return;
    _archive(
      active.copyWith(
        elapsedMillis: active.elapsedMillisAt(now()),
        endedAt: now().toIso8601String(),
        status: TimerStatus.abandoned,
        clearRunningSince: true,
      ),
    );
    await _persistTimer();
    await _syncTimerReminder();
    notifyListeners();
    _scheduleUpload();
  }

  Future<void> completeTimer() async {
    final active = activeTimer;
    if (active == null || !active.isOpen) return;
    if (!active.isFinishedAt(now())) return;
    _archive(
      active.copyWith(
        elapsedMillis: active.targetMillis,
        endedAt: now().toIso8601String(),
        status: TimerStatus.completed,
        clearRunningSince: true,
      ),
    );
    await _persistTimer();
    await _syncTimerReminder();
    await _recordTimerMinutes(active.targetMillis ~/ 60000);
    await _recordAxo(AxoAction.timer, minutes: active.targetMillis ~/ 60000);
    notifyListeners();
    _scheduleUpload();
  }

  void _archive(TimerSession session) {
    activeTimer = null;
    timerHistory = [session, ...timerHistory];
    if (timerHistory.length > AppConfig.timerHistoryLimit) {
      timerHistory = timerHistory.sublist(0, AppConfig.timerHistoryLimit);
    }
  }

  Future<void> _loadTimer() async {
    final snapshot = await timerRepo.load();
    timerEnabled = snapshot.enabled;
    timerMusicMuted = snapshot.musicMuted;
    timerHistory = snapshot.history;
    final active = snapshot.active;
    if (active == null || !active.isOpen) {
      activeTimer = null;
      return;
    }
    if (active.isFinishedAt(now())) {
      _archive(
        active.copyWith(
          elapsedMillis: active.targetMillis,
          endedAt: now().toIso8601String(),
          status: TimerStatus.completed,
          clearRunningSince: true,
        ),
      );
      await _persistTimer();
      await _recordTimerMinutes(active.targetMillis ~/ 60000);
      return;
    }
    activeTimer = active;
  }

  Future<void> _persistTimer() {
    return timerRepo.save(
      TimerSnapshot(
        enabled: timerEnabled,
        musicMuted: timerMusicMuted,
        active: activeTimer,
        history: timerHistory,
      ),
    );
  }

  Future<void> setEveningReminder({
    bool? enabled,
    int? hour,
    int? minute,
  }) async {
    if (hour != null && (hour < 0 || hour > 23)) return;
    if (minute != null && (minute < 0 || minute > 59)) return;
    var changed = false;
    if (enabled != null && enabled != eveningReminderEnabled) {
      eveningReminderEnabled = enabled;
      changed = true;
    }
    if (hour != null && hour != eveningReminderHour) {
      eveningReminderHour = hour;
      changed = true;
    }
    if (minute != null && minute != eveningReminderMinute) {
      eveningReminderMinute = minute;
      changed = true;
    }
    if (!changed) return;
    if (eveningReminderEnabled) {
      await reminders.requestPermission();
    }
    await _persistReminderSettings();
    await _syncEveningReminder();
    notifyListeners();
  }

  Future<void> prepareReminders() async {
    if (!ready) return;
    if (eveningReminderEnabled || moodNudgesEnabled || activeTimer != null) {
      await reminders.requestPermission();
    }
    await syncReminders();
  }

  Future<void> syncReminders() async {
    await _syncTimerReminder();
    await _syncEveningReminder();
    await _syncMoodNudges();
  }

  bool get hasEveningLeftovers => pendingCount + waitingCount > 0;

  Future<void> _handleTimerAction(String actionId) async {
    if (actionId != timerMuteAction) return;
    await setTimerMusicMuted(!timerMusicMuted);
  }

  Future<void> _syncTimerReminder() async {
    final active = activeTimer;
    final done = timerDoneAt(now: now(), active: active);
    if (done == null || !await reminders.hasPermission()) {
      await reminders.stopTimerService();
      await reminders.cancel(ReminderId.timer);
      return;
    }
    final ongoing = ScheduledReminder(
      id: ReminderId.timer,
      when: done,
      title: S.timer,
      body: S.timerOngoing(active?.reason ?? ''),
      actionId: timerMuteAction,
      actionLabel: timerMusicMuted ? S.timerUnmute : S.timerMute,
    );
    await reminders.ensureTimerService(ongoing);
    await reminders.showOngoing(ongoing);
    await reminders.schedule(
      ScheduledReminder(
        id: ReminderId.timer,
        when: done.add(timerDoneBuffer),
        title: S.timerDone,
        body: S.timerNotificationBody(active?.reason ?? ''),
      ),
    );
  }

  Future<void> _syncEveningReminder() async {
    final when = nextEveningAt(
      now: now(),
      hour: eveningReminderHour,
      minute: eveningReminderMinute,
      enabled: eveningReminderEnabled,
      hasLeftovers: hasEveningLeftovers,
    );
    if (when == null || !await reminders.hasPermission()) {
      await reminders.cancel(ReminderId.eveningLeftovers);
      return;
    }
    final today = todayStamp(now());
    final streak = history.currentStreak(today);
    final useStreak = shouldUseStreakNudge(
      enabled: moodNudgesEnabled,
      streak: streak,
      pending: pendingCount,
    );
    final awaitingParent = pendingCount == 0 && waitingCount > 0;
    await reminders.schedule(
      ScheduledReminder(
        id: ReminderId.eveningLeftovers,
        when: when,
        title: S.appName,
        body: useStreak
            ? S.streakNudgeBody(streak, pendingCount)
            : awaitingParent
            ? S.waitingNudgeBody
            : S.eveningReminderBody,
      ),
    );
  }

  Future<void> _syncMoodNudges() async {
    final today = todayStamp(now());
    final allowed = moodNudgesEnabled && await reminders.hasPermission();

    final proudAt = proudNudgeAt(
      now: now(),
      fullToday: _mandatoryComplete(today),
      inForeground: appInForeground,
      enabled: allowed,
      today: today,
      lastProudDay: lastProudDay,
    );
    if (proudAt == null) {
      if (lastProudDay != today) {
        await reminders.cancel(ReminderId.moodProud);
      }
    } else {
      await reminders.schedule(
        ScheduledReminder(
          id: ReminderId.moodProud,
          when: proudAt,
          title: S.appName,
          body: S.proudNudgeBody(history.currentStreak(today)),
        ),
      );
      lastProudDay = today;
      await _persistReminderSettings();
    }

    final missesAt = missesNudgeAt(
      now: now(),
      enabled: allowed && missesYouEnabled,
      lastActiveDay: axo.lastActiveDay,
      lastMissesDay: lastMissesDay,
      today: today,
    );
    if (missesAt == null) {
      final alreadyScheduled =
          lastMissesDay != null && lastMissesDay!.compareTo(today) >= 0;
      if (!alreadyScheduled) {
        await reminders.cancel(ReminderId.moodMisses);
      }
    } else {
      await reminders.schedule(
        ScheduledReminder(
          id: ReminderId.moodMisses,
          when: missesAt,
          title: S.appName,
          body: S.missesYouBody,
        ),
      );
      lastMissesDay = stampFromDate(missesAt);
      await _persistReminderSettings();
    }
  }

  Future<void> setMoodNudges({bool? enabled, bool? missesYou}) async {
    var changed = false;
    if (enabled != null && enabled != moodNudgesEnabled) {
      moodNudgesEnabled = enabled;
      changed = true;
    }
    if (missesYou != null && missesYou != missesYouEnabled) {
      missesYouEnabled = missesYou;
      changed = true;
    }
    if (!changed) return;
    if (moodNudgesEnabled) await reminders.requestPermission();
    await _persistReminderSettings();
    await syncReminders();
    notifyListeners();
  }

  Future<void> _loadReminderSettings() async {
    final snapshot = await reminderSettingsRepo.load();
    eveningReminderEnabled = snapshot.enabled;
    eveningReminderHour = snapshot.hour;
    eveningReminderMinute = snapshot.minute;
    moodNudgesEnabled = snapshot.moodNudgesEnabled;
    missesYouEnabled = snapshot.missesYouEnabled;
    lastProudDay = snapshot.lastProudDay;
    lastMissesDay = snapshot.lastMissesDay;
  }

  Future<void> _persistReminderSettings() {
    return reminderSettingsRepo.save(
      ReminderSettingsSnapshot(
        enabled: eveningReminderEnabled,
        hour: eveningReminderHour,
        minute: eveningReminderMinute,
        moodNudgesEnabled: moodNudgesEnabled,
        missesYouEnabled: missesYouEnabled,
        lastProudDay: lastProudDay,
        lastMissesDay: lastMissesDay,
      ),
    );
  }

  Future<void> _loadCompletionBonus() async {
    final snapshot = await completionBonusRepo.load();
    completionBonusEnabled = snapshot.enabled;
    completionBonusPoints = snapshot.points < 1
        ? AppConfig.defaultCompletionBonusPoints
        : snapshot.points;
    streakBonusEnabled = snapshot.streakEnabled;
    streakBonusMaxPoints = snapshot.streakMaxPoints < 1
        ? AppConfig.defaultStreakBonusMaxPoints
        : snapshot.streakMaxPoints;
  }

  Future<void> _persistCompletionBonus() {
    return completionBonusRepo.save(
      CompletionBonusSnapshot(
        enabled: completionBonusEnabled,
        points: completionBonusPoints,
        streakEnabled: streakBonusEnabled,
        streakMaxPoints: streakBonusMaxPoints,
      ),
    );
  }

  Future<void> _loadDayHighlightSettings() async {
    dayHighlightEnabled = (await dayHighlightSettingsRepo.load()).enabled;
  }

  Future<void> _loadPreviousDayLockSettings() async {
    autoLockPreviousDaysEnabled =
        (await previousDayLockSettingsRepo.load()).enabled;
  }

  Future<void> _prunePlays() async {
    final pruned = plays.pruned(now(), window: playLimitWindow);
    if (pruned.rounds.length == plays.rounds.length) return;
    plays = pruned;
    await gamePlays.save(plays);
  }

  int playsUsed(String gameId) {
    final used = plays.usedToday(gameId, now());
    return used > rewardedPlays ? rewardedPlays : used;
  }

  int playsLeft(String gameId) {
    if (!gameLimitEnabled) return rewardedPlays;
    final left = rewardedPlays - playsUsed(gameId);
    return left < 0 ? 0 : left;
  }

  int get windowUsed {
    if (gamesLocked) return rewardedPlays;
    final n = plays.used(now(), window: playLimitWindow);
    return n > rewardedPlays ? rewardedPlays : n;
  }

  int get windowLeft {
    if (!gameLimitEnabled) return rewardedPlays;
    if (gamesLocked) return 0;
    final left = rewardedPlays - plays.used(now(), window: playLimitWindow);
    return left < 0 ? 0 : left;
  }

  DateTime? get playsUnlocksAt =>
      plays.unlocksAt(now(), window: playLimitWindow, cap: rewardedPlays);

  bool get gamesLocked => gameLimitEnabled && playsUnlocksAt != null;

  Duration get playsCooldown {
    final at = playsUnlocksAt;
    if (at == null) return Duration.zero;
    final left = at.difference(now());
    return left.isNegative ? Duration.zero : left;
  }

  Future<void> markGamePlayed(String gameId) async {
    recentGameIds = [
      gameId,
      for (final id in recentGameIds)
        if (id != gameId) id,
    ];
    await gameRecents.save(recentGameIds);
    notifyListeners();
  }

  /// Records the round for the play window. With limits off, rounds still
  /// update per-game progress, while the award is never blocked by a cap.
  Future<int> tryAwardGamePlay(String gameId, {int? points}) async {
    final award = points ?? AppConfig.gamePlayPoints;
    if (!gameLimitEnabled) {
      plays = plays
          .increment(gameId, now())
          .pruned(now(), window: playLimitWindow);
      await gamePlays.save(plays);
      await _recordGamePlayed();
      await _awardPoints(amount: award, taskId: 'game:$gameId');
      await _recordAxo(AxoAction.game);
      notifyListeners();
      _scheduleUpload();
      return award;
    }
    if (windowLeft <= 0) return 0;
    final scoredAward = playsLeft(gameId) <= 0 ? 0 : award;

    plays = plays
        .increment(gameId, now())
        .pruned(now(), window: playLimitWindow);
    await gamePlays.save(plays);
    await _recordGamePlayed();
    if (scoredAward > 0) {
      await _awardPoints(amount: scoredAward, taskId: 'game:$gameId');
      await _recordAxo(AxoAction.game);
    }
    notifyListeners();
    _scheduleUpload();
    return scoredAward;
  }

  Future<void> submit(String taskId, {String? day}) async {
    await ensureToday();
    final task = _taskOn(taskId, day);
    if (task == null || !task.isPending) return;
    await _update(
      taskId,
      (task) => task.copyWith(status: TaskStatus.submitted),
      day: day,
    );
    if (_isToday(day)) {
      await _recordAxo(AxoAction.submit);
      notifyListeners();
    }
  }

  Future<void> unsubmit(String taskId, {String? day}) {
    return _update(
      taskId,
      (task) =>
          task.isSubmitted ? task.copyWith(status: TaskStatus.pending) : task,
      day: day,
    );
  }

  Future<int> verify(String taskId, {String? day}) {
    return _verifyAndCelebrate([taskId], day: day);
  }

  Future<int> verifySubmittedDaily({String? day}) async {
    await ensureToday();
    return _verifyAndCelebrate([
      for (final task in tasksOn(day ?? todayStamp(now())))
        if (task.isMandatory && task.isSubmitted) task.id,
    ], day: day);
  }

  Future<void> reject(String taskId, {String? day}) =>
      unsubmit(taskId, day: day);

  Future<void> upsertTask(HabitTask task) async {
    await ensureToday();
    final index = tasks.indexWhere((item) => item.id == task.id);
    if (index == -1) {
      tasks = _insertTask(task);
    } else {
      final copy = [...tasks];
      copy[index] = task;
      tasks = copy;
    }
    await _persist();
    await _syncTodayHistory();
    await _syncEveningReminder();
    notifyListeners();
    _scheduleUpload();
  }

  Future<void> deleteTask(String taskId) async {
    await ensureToday();
    tasks = [
      for (final task in tasks)
        if (task.id != taskId) task,
    ];
    await _persist();
    await _syncTodayHistory();
    await _syncEveningReminder();
    notifyListeners();
    _scheduleUpload();
  }

  Future<void> reorderTasks(int oldIndex, int newIndex) async {
    await ensureToday();
    if (oldIndex == newIndex) return;
    final copy = [...tasks];
    final task = copy.removeAt(oldIndex);
    copy.insert(newIndex, task);
    tasks = copy;
    notifyListeners();
    await _persist();
  }

  Future<void> reorderDailyTasks(int oldIndex, int newIndex) async {
    await ensureToday();
    if (oldIndex == newIndex) return;
    final daily = dailyTasks;
    final moved = daily.removeAt(oldIndex);
    daily.insert(newIndex, moved);
    var index = 0;
    tasks = [
      for (final task in tasks)
        if (task.isMandatory && !task.todayOnly) daily[index++] else task,
    ];
    notifyListeners();
    await _persist();
  }

  Future<void> reorderDailyOptionalTasks(int oldIndex, int newIndex) async {
    await ensureToday();
    if (oldIndex == newIndex) return;
    final optional = dailyOptionalTasks;
    final moved = optional.removeAt(oldIndex);
    optional.insert(newIndex, moved);
    var index = 0;
    tasks = [
      for (final task in tasks)
        if (task.optional && !task.todayOnly) optional[index++] else task,
    ];
    notifyListeners();
    await _persist();
  }

  List<HabitTask> _insertTask(HabitTask task) {
    if (task.todayOnly) return [...tasks, task];
    if (task.optional) {
      final extrasStart = tasks.indexWhere((item) => item.todayOnly);
      if (extrasStart == -1) return [...tasks, task];
      return [
        ...tasks.sublist(0, extrasStart),
        task,
        ...tasks.sublist(extrasStart),
      ];
    }
    final restStart = tasks.indexWhere(
      (item) => item.optional || item.todayOnly,
    );
    if (restStart == -1) return [...tasks, task];
    return [...tasks.sublist(0, restStart), task, ...tasks.sublist(restStart)];
  }

  Future<void> upsertGoal(RewardGoal goal) async {
    final index = goals.indexWhere((item) => item.id == goal.id);
    if (index == -1) {
      goals = [...goals, goal];
    } else {
      final copy = [...goals];
      copy[index] = goal.copyWith(completedOn: copy[index].completedOn);
      goals = copy;
    }
    await _persistGoals();
    notifyListeners();
    _scheduleUpload();
  }

  Future<void> deleteGoal(String goalId) async {
    goals = [
      for (final goal in goals)
        if (goal.id != goalId) goal,
    ];
    await _persistGoals();
    notifyListeners();
    _scheduleUpload();
  }

  Future<void> reorderGoals(int oldIndex, int newIndex) async {
    if (oldIndex == newIndex) return;
    final active = activeGoals;
    final moved = active.removeAt(oldIndex);
    active.insert(newIndex, moved);
    var index = 0;
    goals = [
      for (final goal in goals)
        if (goal.isCompleted) goal else active[index++],
    ];
    notifyListeners();
    await _persistGoals();
  }

  Future<bool> spendGoal(String goalId, {bool celebrate = true}) async {
    final index = goals.indexWhere((item) => item.id == goalId);
    if (index == -1) return false;
    final goal = goals[index];
    if (goal.isCompleted) return false;
    final next = await pointsRepo.spend(amount: goal.cost, goalId: goal.id);
    if (next == null) return false;
    totalPoints = next;
    goals = [
      for (final item in goals)
        if (item.id == goalId)
          item.copyWith(completedOn: todayStamp(now()))
        else
          item,
    ];
    await _persistGoals();
    _scheduleUpload();
    if (celebrate && celebrateFor > Duration.zero) {
      celebrating = true;
      notifyListeners();
      await Future<void>.delayed(celebrateFor);
      celebrating = false;
    }
    notifyListeners();
    return true;
  }

  DayProgress? progressFor(String day) => history[day];

  int get streak => history.currentStreak(todayStamp(now()));

  BadgeStats get badgeStats => BadgeStats(
    tasks: history.days.values.fold(0, (sum, day) => sum + day.completed),
    bestStreak: history.bestStreak,
    goodThings: history.highlights.length,
    games: achievements.gamesPlayed,
    perfectDays: history.days.values.where((day) => day.isFull).length,
    points: achievements.pointsEarned,
    goals: goals.where((goal) => goal.isCompleted).length,
    activeDays: history.activeDays,
    timerMinutes: achievements.timerMinutes,
    goodStreak: history.goodStreak,
    perfectWeekends: history.perfectWeekends,
    daysWithAxo: history.activatedOn == null
        ? 0
        : daysSinceStamp(history.activatedOn, todayStamp(now())) + 1,
  );

  bool isBadgeEarned(HabitBadge badge) =>
      badgeStats.of(badge.kind) >= badge.target;

  /// Next badge of [kind] the child is working towards, if any.
  HabitBadge? nextBadge(BadgeKind kind) =>
      nextBadgeFor(kind, badgeStats.of(kind));

  String? badgeEarnedOn(String badgeId) => achievements.earnedOn(badgeId);

  /// Marks every badge whose milestone is reached but that was never
  /// announced. Returns the new badges so a caller can celebrate them.
  Future<List<HabitBadge>> awardNewBadges() async {
    final stats = badgeStats;
    final stamp = todayStamp(now());
    final earned = <HabitBadge>[];
    var next = achievements.earned;
    for (final badge in badgeCatalog) {
      if (stats.of(badge.kind) < badge.target) continue;
      if (next.containsKey(badge.id)) continue;
      next = {...next, badge.id: stamp};
      earned.add(badge);
    }
    if (earned.isEmpty) return const [];
    achievements = achievements.copyWith(earned: next);
    await _persistAchievements();
    notifyListeners();
    return earned;
  }

  /// Every "something good" note, newest first.
  List<({String day, String note})> get goodThings => [
    for (final entry in history.highlights.entries)
      (day: entry.key, note: entry.value),
  ]..sort((a, b) => b.day.compareTo(a.day));

  int get daysSinceAxoActive =>
      daysSinceStamp(axo.lastActiveDay, todayStamp(now()));

  AxolotlMood get axoMood => axoMoodFor(
    state: axo,
    celebrating: celebrating,
    pending: pendingCount,
    waiting: waitingCount,
    verified: verifiedCount,
    daysSinceActive: daysSinceAxoActive,
  );

  Future<void> _recordGamePlayed() async {
    achievements = achievements.copyWith(
      gamesPlayed: achievements.gamesPlayed + 1,
    );
    await _persistAchievements();
  }

  /// Awards points and remembers the lifetime total for the points badges.
  Future<void> _awardPoints({
    required int amount,
    required String taskId,
  }) async {
    totalPoints = await pointsRepo.award(amount: amount, taskId: taskId);
    if (amount <= 0) return;
    achievements = achievements.copyWith(
      pointsEarned: achievements.pointsEarned + amount,
    );
    await _persistAchievements();
  }

  /// Focused minutes from a finished timer, for the timer badges.
  Future<void> _recordTimerMinutes(int minutes) async {
    if (minutes <= 0) return;
    achievements = achievements.copyWith(
      timerMinutes: achievements.timerMinutes + minutes,
    );
    await _persistAchievements();
  }

  Future<void> _recordAxo(AxoAction action, {int minutes = 0}) async {
    final today = todayStamp(now());
    final next = axo.apply(action, today: today, minutes: minutes);
    if (identical(next, axo)) return;
    axo = next;
    await axoRepo.save(axo);
  }

  /// Called when the app moves between foreground and background. Proud
  /// nudges are only scheduled while the child is not looking at the app.
  Future<void> setAppForeground(bool value) async {
    if (appInForeground == value) return;
    appInForeground = value;
    if (!ready) return;
    if (value) {
      await reminders.cancel(ReminderId.moodProud);
      if (lastProudDay == todayStamp(now())) {
        lastProudDay = null;
        await _persistReminderSettings();
      }
    }
    await ensureToday();
    await syncReminders();
  }

  List<HabitTask> tasksOn(String day) {
    final list = _isToday(day) ? tasks : days[day]?.tasks ?? const [];
    final date = _isToday(day) ? now() : dateFromStamp(day);
    return [
      for (final task in list)
        if (task.showsOn(date)) task,
    ];
  }

  bool canCompleteDay(String day) {
    final today = todayStamp(now());
    if (day.compareTo(today) > 0) return false;
    if (day == today) return true;
    return days.containsKey(day);
  }

  /// Previous days can be locked by a parent. Locked days cannot be
  /// marked or verified. Today is never locked. Default is unlocked.
  bool isDayLocked(String day) {
    if (_isToday(day)) return false;
    return history.lockedOn(day);
  }

  String? highlightOn(String day) => history.highlightOn(day);

  Future<void> saveDayHighlight(String day, String note) async {
    final next = history.withHighlight(day, note);
    if (identical(next, history)) return;
    history = next;
    await historyRepo.save(history);
    if (next.highlightOn(day) != null) {
      await _recordAxo(AxoAction.highlight);
    }
    notifyListeners();
    _scheduleUpload();
  }

  Future<void> setDayLocked(String day, bool locked) async {
    if (_isToday(day)) return;
    final next = locked
        ? history.withLockedDay(day)
        : history.withUnlockedDay(day);
    if (next.lockedDays.length == history.lockedDays.length &&
        next.lockedOn(day) == history.lockedOn(day)) {
      return;
    }
    history = next;
    await historyRepo.save(history);
    notifyListeners();
    _scheduleUpload();
  }

  /// Every known day before today: task snapshots and history rollups.
  Set<String> _previousDayStamps() {
    final today = todayStamp(now());
    bool isPrevious(String day) => day.compareTo(today) < 0;
    return {
      for (final day in days.keys)
        if (isPrevious(day)) day,
      for (final day in history.days.keys)
        if (isPrevious(day)) day,
    };
  }

  /// Locks previous days in [history] without saving; the caller persists.
  /// With [fromDay], only days from that stamp on lock — the ones that just
  /// became previous at a midnight rollover. Returns how many days locked.
  int _applyLockedPreviousDays({String? fromDay}) {
    final fresh = {
      for (final day in _previousDayStamps())
        if (fromDay == null || day.compareTo(fromDay) >= 0) day,
    }.difference(history.lockedDays.toSet());
    if (fresh.isEmpty) return 0;
    history = history.withLockedDays(fresh);
    return fresh.length;
  }

  /// Locks every previous day right now, whatever the automatic setting.
  /// Returns how many days were newly locked.
  Future<int> lockAllPreviousDays() async {
    final locked = _applyLockedPreviousDays();
    if (locked == 0) return 0;
    await historyRepo.save(history);
    notifyListeners();
    _scheduleUpload();
    return locked;
  }

  BackupSnapshot exportBackup() {
    final today = TaskSnapshot(
      day: _loadedDay ?? todayStamp(now()),
      tasks: tasks,
    );
    return BackupSnapshot(
      exportedAt: now(),
      points: totalPoints,
      onboardingComplete: onboardingComplete,
      tasks: today,
      taskDays: {...days, today.day: today},
      goals: goals,
      history: history,
      plays: plays,
      strikes: strikes,
      strikeDay: strikeDay,
      penaltyPoints: penaltyPoints,
      gameLimitEnabled: gameLimitEnabled,
      rewardedPlays: rewardedPlays,
      playLimitMinutes: playLimitMinutes,
      completionBonusEnabled: completionBonusEnabled,
      completionBonusPoints: completionBonusPoints,
      streakBonusEnabled: streakBonusEnabled,
      streakBonusMaxPoints: streakBonusMaxPoints,
      dayHighlightEnabled: dayHighlightEnabled,
      autoLockPreviousDaysEnabled: autoLockPreviousDaysEnabled,
      eveningReminderEnabled: eveningReminderEnabled,
      eveningReminderHour: eveningReminderHour,
      eveningReminderMinute: eveningReminderMinute,
      moodNudgesEnabled: moodNudgesEnabled,
      missesYouEnabled: missesYouEnabled,
      axo: axo,
      language: language.code,
      achievements: achievements,
      timer: TimerSnapshot(
        enabled: timerEnabled,
        musicMuted: timerMusicMuted,
        active: activeTimer,
        history: timerHistory,
      ),
    );
  }

  Future<void> importBackup(BackupSnapshot snapshot) async {
    final rollback = exportBackup();
    final days = mergedDays(
      onPhone: rollback.allTaskDays,
      inFile: snapshot.allTaskDays,
    );
    try {
      await _writeBackup(snapshot, days: days);
      await load();
    } catch (_) {
      try {
        await _writeBackup(rollback);
      } catch (_) {}
      try {
        await load();
      } catch (_) {}
      rethrow;
    }
  }

  /// Restoring a backup must not throw away work the phone already has.
  ///
  /// A file can be older than the phone, or come from an app version that did
  /// not keep every day, so a plain replace silently blanks finished days: the
  /// day is either dropped or rebuilt from the newest day's template as
  /// pending. Nothing is deleted: a day the file does not know stays, a task
  /// the file does not carry stays too, and when both sides know a task the
  /// higher status wins, the same rule a refresh uses. On a fresh phone the two
  /// lists hold the same ids, so the union only shows up where the tasks really
  /// did differ.
  static Map<String, TaskSnapshot> mergedDays({
    required Map<String, TaskSnapshot> onPhone,
    required Map<String, TaskSnapshot> inFile,
  }) {
    final merged = Map<String, TaskSnapshot>.of(onPhone);
    for (final entry in inFile.entries) {
      final mine = merged[entry.key];
      if (mine == null) {
        merged[entry.key] = entry.value;
        continue;
      }
      final fromFile = {for (final task in entry.value.tasks) task.id: task};
      final tasks = <HabitTask>[];
      for (final task in mine.tasks) {
        final other = fromFile.remove(task.id);
        tasks.add(
          other == null
              ? task
              : other.copyWith(
                  status: task.status.index >= other.status.index
                      ? task.status
                      : other.status,
                ),
        );
      }
      tasks.addAll(fromFile.values);
      merged[entry.key] = TaskSnapshot(day: entry.key, tasks: tasks);
    }
    return merged;
  }

  // ------------------------------------------------------- parent backend

  bool get isLinked => sync.isLinked;

  /// The parent revoked this phone's token: nothing can be sent or pulled
  /// until a new code is claimed. The link itself (and the device id) stays,
  /// so a re-link can send that id back and keep the child's history.
  bool get syncRevoked => syncFailure == AxoSyncFailure.unauthorized;

  Future<void> _loadSync() async {
    sync = await syncRepo.load();
    _armSyncPoll();
  }

  /// How often a linked, open app asks the parent for changes. A strike given
  /// in the parent app should not wait for the next app start.
  static const syncPollInterval = Duration(minutes: 5);

  void _armSyncPoll() {
    _syncPollTimer?.cancel();
    _syncPollTimer = null;
    if (!_watchClock || !isLinked || syncRevoked) return;
    _syncPollTimer = Timer.periodic(syncPollInterval, (_) {
      if (!isLinked || syncRevoked) {
        _syncPollTimer?.cancel();
        _syncPollTimer = null;
        return;
      }
      if (!appInForeground || syncing) return;
      unawaited(syncNow());
    });
  }

  /// Called with a link request from the OS (QR code) before the child has
  /// agreed to it.
  void offerConnect(AxoLinkRequest request) {
    pendingConnect = request;
    notifyListeners();
  }

  void dismissConnect() {
    if (pendingConnect == null) return;
    pendingConnect = null;
    notifyListeners();
  }

  /// Claims [request]'s code, keeps the device token, then sends the first
  /// export. A failed first upload does not undo the link.
  Future<bool> connectDevice(AxoLinkRequest request, {String? name}) async {
    // A bare code is enough: use the server in the input, else the one already
    // stored, else the app default. The backend echoes its own URL on claim,
    // so a wrong guess is corrected by the server's answer.
    final server =
        request.server ?? sync.serverUri ?? AppConfig.defaultServerUri;
    if (syncing) return false;
    syncing = true;
    syncFailure = null;
    notifyListeners();
    final api = apiFactory(server);
    try {
      final device = await api.claim(
        code: request.code,
        name: name ?? AppConfig.appName,
        platform: syncPlatformName(),
        // The record this phone had before a parent unlinked it, so a re-link
        // keeps the child's history and points instead of forking a new one.
        deviceId: sync.deviceId,
      );
      try {
        await syncRepo.writeToken(device.token);
      } catch (_) {
        syncFailure = AxoSyncFailure.storage;
        return false;
      }
      sync = AxoSyncSnapshot(
        server: _normalizeServer(device.server ?? server),
        deviceId: device.deviceId,
        deviceName: device.deviceName.isEmpty
            ? AppConfig.appName
            : device.deviceName,
        lastUploadedAt: sync.lastUploadedAt,
      );
      await syncRepo.save(sync);
      pendingConnect = null;
      _armSyncPoll();
      notifyListeners();
      await _syncOnce();
      await onLinked?.call();
      return true;
    } on AxoApiException catch (error) {
      syncFailure = AxoSyncFailure.from(error);
      return false;
    } finally {
      api.close();
      syncing = false;
      notifyListeners();
    }
  }

  /// Pulls the parent's tasks and decisions, then uploads a fresh export.
  Future<bool> syncNow() async {
    if (syncing) return false;
    syncing = true;
    syncFailure = null;
    notifyListeners();
    try {
      // Download first, then upload: the parent's answers are merged into the
      // local state before this phone's export goes out, so the upload carries
      // the merged result rather than a copy that is about to change.
      return await _syncOnce();
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  /// Forgets the device token on this phone. The parent keeps the child's
  /// history until they remove the device on their side.
  Future<void> unlinkDevice() async {
    _syncPollTimer?.cancel();
    _syncPollTimer = null;
    _uploadTimer?.cancel();
    _uploadTimer = null;
    _pullTimer?.cancel();
    _pullTimer = null;
    _uploadQueued = false;
    await syncRepo.writeToken(null);
    sync = const AxoSyncSnapshot();
    pendingConnect = null;
    syncFailure = null;
    lastAppliedTasks = 0;
    lastAppliedStatuses = 0;
    lastAppliedGoals = 0;
    lastAppliedStrikes = 0;
    lastAppliedPoints = 0;
    lastAppliedEvents = 0;
    seenParentEvents = [];
    pendingParentEvents.clear();
    _pendingResumeSync = false;
    // Keep the persisted ledger (a re-link must not re-show old events) but
    // drop the resume-sync marker: there is nothing to pull until a new link.
    final storedEvents = await parentEventsRepo.load();
    if (storedEvents.pendingResumeSync) {
      await parentEventsRepo.save(
        ParentEventsState(
          seenEventIds: storedEvents.seenEventIds,
          pendingResumeSync: false,
        ),
      );
    }
    await syncRepo.save(sync);
    notifyListeners();
  }

  /// Last sync younger than [maxAge], so a resume does not hammer the server.
  bool get syncIsFresh {
    final last = sync.lastSyncedAt;
    if (last == null) return false;
    return now().difference(last) < const Duration(minutes: 5);
  }

  /// Sends the current state soon after a local change, coalescing bursts.
  void _scheduleUpload() {
    if (!isLinked || syncRevoked) return;
    _uploadTimer?.cancel();
    _uploadTimer = Timer(syncDebounce, () {
      _uploadTimer = null;
      unawaited(_flushUpload());
    });
  }

  /// Pulls the parent's changes shortly after a foreground push, so the list
  /// matches the snackbar instead of waiting for the poll. Bursts of pushes
  /// (a parent editing several tasks at once) coalesce into one pull.
  void pullAfterParentEvent() {
    if (!isLinked || syncRevoked) return;
    _pullTimer?.cancel();
    _pullTimer = Timer(syncDebounce, () {
      _pullTimer = null;
      unawaited(syncNow());
    });
  }

  /// Upload-only pass used by [_scheduleUpload]: no pull, no spinner.
  Future<void> _flushUpload() async {
    if (!isLinked || syncRevoked) return;
    if (syncing) {
      _uploadQueued = true;
      return;
    }
    final server = sync.serverUri;
    final token = await syncRepo.readToken();
    if (server == null || token == null || token.isEmpty) return;
    syncing = true;
    final api = apiFactory(server);
    try {
      await _uploadIfChanged(api, token);
      syncFailure = null;
    } on AxoApiException catch (error) {
      syncFailure = AxoSyncFailure.from(error);
      notifyListeners();
    } finally {
      api.close();
      syncing = false;
      if (_uploadQueued) {
        _uploadQueued = false;
        _scheduleUpload();
      }
    }
  }

  /// Uploads the export unless it is identical to the last one sent, so an
  /// idle phone does not re-send history the parent already has.
  Future<void> _uploadIfChanged(AxoApi api, String token) async {
    final export = exportBackup();
    final hash = _exportHash(export);
    if (hash == sync.lastUploadHash) return;
    await api.upload(token: token, body: export.encode());
    sync = sync.copyWith(
      lastUploadedAt: export.exportedAt.toLocal(),
      lastUploadHash: hash,
    );
    await syncRepo.save(sync);
    notifyListeners();
  }

  /// Stable fingerprint of the export payload, ignoring `exportedAt` so a
  /// timestamp alone never triggers an upload.
  static String _exportHash(BackupSnapshot export) {
    final payload = jsonEncode(export.toJson()['data']);
    var a = 0x811c9dc5;
    var b = 0x9e3779b9;
    for (final byte in utf8.encode(payload)) {
      a = ((a << 5) - a + byte) & 0xFFFFFFFF;
      b = ((b << 7) - b + byte) & 0xFFFFFFFF;
    }
    return '${a.toRadixString(16)}-${b.toRadixString(16)}';
  }

  @override
  void dispose() {
    _uploadTimer?.cancel();
    _pullTimer?.cancel();
    _dayTimer?.cancel();
    super.dispose();
  }

  Future<bool> _syncOnce() async {
    final server = sync.serverUri;
    final token = await syncRepo.readToken();
    if (server == null || token == null || token.isEmpty) {
      syncFailure = AxoSyncFailure.notLinked;
      return false;
    }
    final api = apiFactory(server);
    try {
      final changes = await api.changes(token: token, since: sync.lastSyncedAt);
      // Events may have been shown by the FCM handler in a separate isolate
      // since we last loaded; re-read the ledger so we never surface a
      // duplicate (and reload its storage first — that isolate has its own
      // SharedPreferences cache).
      await refreshParentEventsFromStorage();
      lastAppliedTasks = await _applyRemoteTasks(changes.tasks);
      lastAppliedStatuses = await _applyRemoteStatuses(changes.statuses);
      // Remember which goals the child had already redeemed before this
      // pull. A parent redemption also queues a negative point command for
      // the goal's cost; that command must not charge a goal the child
      // already paid for locally.
      final completedBeforeSync = {
        for (final goal in goals)
          if (goal.isCompleted) goal.id,
      };
      lastAppliedGoals = await _applyRemoteGoals(changes.goals);
      lastAppliedStrikes = await _applyStrikeCommands(
        api,
        token,
        changes.strikeCommands,
      );
      lastAppliedPoints = await _applyPointCommands(
        api,
        token,
        changes.pointCommands,
        completedBeforeSync: completedBeforeSync,
      );
      lastAppliedEvents = await _applyParentEvents(api, token, changes.events);
      await _uploadIfChanged(api, token);
      sync = sync.copyWith(lastSyncedAt: changes.serverTime);
      await syncRepo.save(sync);
      // The pull is caught up, so a resume no longer needs a forced sync.
      if (_pendingResumeSync) {
        _pendingResumeSync = false;
        await _persistParentEvents();
      }
      syncFailure = null;
      return true;
    } on AxoApiException catch (error) {
      syncFailure = AxoSyncFailure.from(error);
      return false;
    } finally {
      api.close();
    }
  }

  HabitTask? _localTask(String taskId) {
    for (final task in tasks) {
      if (task.id == taskId) return task;
    }
    return null;
  }

  Future<int> _applyRemoteTasks(List<AxoRemoteTask> rows) async {
    var applied = 0;
    for (final row in rows) {
      final local = _localTask(row.taskId);
      if (row.archived) {
        if (local == null) continue;
        await deleteTask(row.taskId);
        applied += 1;
        continue;
      }
      if (row.title.trim().isEmpty) continue;
      if (local != null &&
          local.title == row.title &&
          local.points == row.points &&
          local.icon == row.icon &&
          local.optional == row.optional &&
          local.todayOnly == row.todayOnly &&
          _sameWeekdays(local.weekdays, row.weekdays)) {
        continue;
      }
      await upsertTask(
        HabitTask(
          id: row.taskId,
          title: row.title,
          points: row.points,
          icon: row.icon,
          status: local?.status ?? TaskStatus.pending,
          todayOnly: row.todayOnly,
          optional: row.optional,
          weekdays: row.weekdays,
        ),
      );
      applied += 1;
    }
    return applied;
  }

  /// Goals a parent added, edited, archived or marked redeemed arrive through
  /// /changes. A new goal joins the local list; an archived one is removed; an
  /// edit keeps the local completion date (the child's redemption is not
  /// undone by a rename); a parent's redemption marks an active goal completed
  /// while keeping any local date the child already has. Points stay
  /// phone-owned and are not changed here.
  Future<int> _applyRemoteGoals(List<AxoRemoteGoal> rows) async {
    var applied = 0;
    for (final row in rows) {
      if (row.goalId.isEmpty) continue;
      final index = goals.indexWhere((goal) => goal.id == row.goalId);
      if (row.archived) {
        if (index == -1) continue;
        await deleteGoal(row.goalId);
        applied += 1;
        continue;
      }
      final title = row.title.trim();
      if (title.isEmpty || row.cost <= 0) continue;
      final icon = row.icon.isEmpty ? 'star' : row.icon;
      final completedOn = row.completedOn;
      if (index != -1) {
        final local = goals[index];
        final needsCompletion = completedOn != null && !local.isCompleted;
        if (local.title == title &&
            local.cost == row.cost &&
            local.icon == icon &&
            !needsCompletion) {
          continue;
        }
      }
      await upsertGoal(
        RewardGoal(
          id: row.goalId,
          title: title,
          cost: row.cost,
          icon: icon,
          completedOn: completedOn,
        ),
      );
      applied += 1;
    }
    return applied;
  }

  /// A parent's point award or retraction arrives as a command. The delta goes
  /// through [adjustPoints] so clamping at zero and the upload schedule stay
  /// exactly the same as a change made on the phone.
  ///
  /// Applied ids are remembered before the ack, so a lost ack re-offers the
  /// command without applying it twice.
  Future<int> _applyPointCommands(
    AxoApi api,
    String token,
    List<AxoPointCommand> commands, {
    Set<String> completedBeforeSync = const {},
  }) async {
    if (commands.isEmpty) return 0;
    final acked = <String>[];
    var applied = 0;
    for (final command in commands) {
      if (command.id.isEmpty) continue;
      if (appliedPointCommands.contains(command.id)) {
        acked.add(command.id);
        continue;
      }
      final alreadyPaid =
          command.goalId.isNotEmpty &&
          completedBeforeSync.contains(command.goalId);
      if (command.delta != 0 && !alreadyPaid) {
        await adjustPoints(command.delta);
      }
      appliedPointCommands = [...appliedPointCommands, command.id];
      if (appliedPointCommands.length > _strikeLedgerCap) {
        appliedPointCommands = appliedPointCommands.sublist(
          appliedPointCommands.length - _strikeLedgerCap,
        );
      }
      await _persistPointCommands();
      acked.add(command.id);
      applied += 1;
    }
    if (acked.isNotEmpty) {
      try {
        await api.ackPoints(token: token, ids: acked);
      } on AxoApiException {
        // The ledger above already stops a second apply; the next sync retries.
      }
    }
    return applied;
  }

  /// A parent's strike decision arrives as a command. Applying it through
  /// [addStrike] and [clearStrikes] keeps the penalty, the strike day and Axo's
  /// reaction identical to a strike given on the phone.
  ///
  /// Applied ids are remembered before the ack, so a lost ack makes the server
  /// offer the command again without the strike landing twice.
  Future<int> _applyStrikeCommands(
    AxoApi api,
    String token,
    List<AxoStrikeCommand> commands,
  ) async {
    if (commands.isEmpty) return 0;
    final acked = <String>[];
    var applied = 0;
    for (final command in commands) {
      if (command.id.isEmpty) continue;
      if (appliedStrikeCommands.contains(command.id)) {
        acked.add(command.id);
        continue;
      }
      if (command.isAdd) {
        await addStrike();
      } else if (command.isClear) {
        await clearStrikes();
      } else {
        // Unknown action: drop it so it does not come back on every sync.
        acked.add(command.id);
        continue;
      }
      appliedStrikeCommands = [...appliedStrikeCommands, command.id];
      if (appliedStrikeCommands.length > _strikeLedgerCap) {
        appliedStrikeCommands = appliedStrikeCommands.sublist(
          appliedStrikeCommands.length - _strikeLedgerCap,
        );
      }
      await _persistStrikes();
      acked.add(command.id);
      applied += 1;
    }
    if (acked.isNotEmpty) {
      try {
        await api.ackStrikes(token: token, ids: acked);
      } on AxoApiException {
        // The ledger above already stops a second apply; the next sync retries.
      }
    }
    return applied;
  }

  static const _strikeLedgerCap = 50;

  static const _parentEventLedgerCap = 200;

  /// Re-reads the persisted parent-events ledger so a flag written by the FCM
  /// background isolate — a separate isolate with its own SharedPreferences
  /// cache — is picked up when the app comes back to the foreground. Called on
  /// resume before the freshness gate decides whether to pull. Safe to call
  /// any time; the ledger merge is idempotent.
  Future<void> refreshParentEventsFromStorage() async {
    await reloadStorage?.call();
    await _loadParentEvents();
  }

  Future<void> _loadParentEvents() async {
    final storedState = await parentEventsRepo.load();
    final stored = storedState.seenEventIds;
    // The FCM background handler (a separate isolate) may have added ids to
    // prefs after we loaded; merge them in without dropping ids we have only
    // in memory (a foreground push that has not persisted yet).
    seenParentEvents = <String>[
      ...stored,
      for (final id in seenParentEvents)
        if (!stored.contains(id)) id,
    ];
    if (storedState.pendingResumeSync) _pendingResumeSync = true;
  }

  Future<void> _persistParentEvents() {
    return parentEventsRepo.save(
      ParentEventsState(
        seenEventIds: seenParentEvents,
        pendingResumeSync: _pendingResumeSync,
      ),
    );
  }

  void _rememberParentEvent(String id) {
    seenParentEvents = [...seenParentEvents, id];
    if (seenParentEvents.length > _parentEventLedgerCap) {
      seenParentEvents = seenParentEvents.sublist(
        seenParentEvents.length - _parentEventLedgerCap,
      );
    }
    unawaited(_persistParentEvents());
  }

  /// The single entry point for a parent event, from a push (foreground or
  /// background) or from the sync pull. First arrival shows it; the id ledger
  /// stops every later copy of the same event.
  void receiveParentEvent(ParentEvent event) {
    // A parent that unlinked this phone (or the phone that unlinked itself)
    // must not keep receiving their actions: the server stops pushing on revoke,
    // and this guard covers events already in flight or pulled without a live
    // link.
    if (!isLinked || syncRevoked) return;
    if (event.id.isEmpty || seenParentEvents.contains(event.id)) return;
    if (!appInForeground) _pendingResumeSync = true;
    _rememberParentEvent(event.id);
    if (appInForeground) {
      pendingParentEvents.add(event);
    } else {
      // The app is not on screen (can only happen from the FCM background
      // handler — the sync pull runs only in the foreground), so surface it as
      // an OS notification instead of a banner and pull on the next resume so
      // the list matches the notification the child just saw.
      unawaited(_showParentEventNotification(event));
    }
    notifyListeners();
  }

  Future<void> _showParentEventNotification(ParentEvent event) async {
    await reminders.showNow(parentEventReminder(event));
  }

  /// Removes an event whose banner the app has shown.
  void dismissParentEvent(ParentEvent event) {
    if (!pendingParentEvents.remove(event)) return;
    notifyListeners();
  }

  /// Applies the parent events /changes offered. Events already shown (by the
  /// FCM handler or an earlier pull) are still acked so the server retires
  /// them; the ledger prevents them from showing twice.
  Future<int> _applyParentEvents(
    AxoApi api,
    String token,
    List<ParentEvent> events,
  ) async {
    if (events.isEmpty) return 0;
    final acked = <String>[];
    var applied = 0;
    for (final event in events) {
      if (event.id.isEmpty) continue;
      if (seenParentEvents.contains(event.id)) {
        acked.add(event.id);
        continue;
      }
      receiveParentEvent(event);
      applied += 1;
      acked.add(event.id);
    }
    if (acked.isNotEmpty) {
      try {
        await api.ackEvents(token: token, ids: acked);
      } on AxoApiException {
        // The ledger above already stops a second show; the next sync retries.
      }
    }
    return applied;
  }

  /// Registers this phone's FCM token with the parent backend so parent
  /// actions can push. Returns whether the registration landed; the caller
  /// retries when it did not, so a transient failure at link time is not lost
  /// for the whole session. The sync pull never depends on it.
  Future<bool> registerPushToken(String token) async {
    if (!isLinked || syncRevoked || token.isEmpty) return false;
    final server = sync.serverUri;
    if (server == null) return false;
    final deviceToken = await syncRepo.readToken();
    if (deviceToken == null || deviceToken.isEmpty) return false;
    final api = apiFactory(server);
    try {
      await api.registerPush(
        token: deviceToken,
        pushToken: token,
        platform: syncPlatformName(),
      );
      return true;
    } on AxoApiException {
      return false;
    } finally {
      api.close();
    }
  }

  /// Applies the parent's decisions for today, and their verifications for any
  /// earlier day.
  ///
  /// A merge keeps the higher state: verified over completed, completed over
  /// none. The phone may have finished a task while the parent's answer was in
  /// flight, and neither side's copy should undo the other's progress, so a
  /// refresh raises a task and never lowers it. Earlier days are history and
  /// only take a verification, because sending a task back would rewrite points
  /// that are already settled.
  Future<int> _applyRemoteStatuses(List<AxoRemoteStatus> rows) async {
    if (rows.isEmpty) return 0;
    final today = todayStamp(now());
    var applied = 0;
    for (final row in rows) {
      final isToday = row.day == today;
      final remote = TaskStatus.fromWire(row.status);
      if (remote == null) continue;
      // The phone is the only writer of its own status transitions. A row it
      // uploaded earlier comes back on the next pull; applying that echo would
      // raise a task the child has just sent back to pending.
      if (row.updatedBy == 'kid') continue;
      if (!isToday && remote != TaskStatus.verified) continue;
      // A parent verification from the companion app overrides the lock:
      // the lock stops the child marking a past day late, not the parent
      // approving it.
      final task = _taskOn(row.taskId, isToday ? null : row.day);
      if (task == null) continue;
      if (remote.index <= task.status.index) continue;
      if (remote == TaskStatus.submitted) {
        await _update(
          task.id,
          (item) => item.copyWith(status: TaskStatus.submitted),
        );
      } else {
        final wasComplete = _mandatoryComplete(isToday ? null : row.day);
        await _awardPoints(amount: task.points, taskId: task.id);
        await _update(
          task.id,
          (item) => item.copyWith(status: TaskStatus.verified),
          day: isToday ? null : row.day,
          ignoreLock: true,
        );
        if (isToday) {
          await _recordAxo(AxoAction.verify);
        }
        final bonus = await _maybeAwardCompletionBonus(
          day: isToday ? null : row.day,
          wasComplete: wasComplete,
        );
        if (bonus > 0) {
          // The child was not on this screen when the parent finished the day,
          // so the app owes them the same dialog it shows live, naming the day
          // that got verified.
          pendingDayBonuses.add(
            CompletedDayBonus(
              day: row.day,
              points: bonus,
              streakPoints: lastStreakBonus,
            ),
          );
          pendingHighlightDay = null;
          notifyListeners();
        }
      }
      applied += 1;
    }
    return applied;
  }

  static bool _sameWeekdays(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (a[index] != b[index]) return false;
    }
    return true;
  }

  static String _normalizeServer(Uri server) {
    var value = server.toString();
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value;
  }

  Future<void> _writeBackup(
    BackupSnapshot snapshot, {
    Map<String, TaskSnapshot>? days,
  }) async {
    await pointsRepo.setTotal(snapshot.points);
    await taskRepo.replaceAll(days ?? snapshot.allTaskDays);
    await goalRepo.save(snapshot.goals);
    await historyRepo.save(snapshot.history);
    await gamePlays.save(snapshot.plays);
    await axoRepo.save(snapshot.axo);
    await onboardingFlags.setComplete(snapshot.onboardingComplete);
    await strikesRepo.save(
      StrikeSnapshot(
        count: snapshot.strikes,
        day: snapshot.strikeDay,
        penaltyPoints: snapshot.penaltyPoints,
      ),
    );
    await gameLimitRepo.save(
      GameLimitSnapshot(
        enabled: snapshot.gameLimitEnabled,
        rewardedPlays: snapshot.rewardedPlays,
        playLimitMinutes: snapshot.playLimitMinutes,
      ),
    );
    await completionBonusRepo.save(
      CompletionBonusSnapshot(
        enabled: snapshot.completionBonusEnabled,
        points: snapshot.completionBonusPoints,
        streakEnabled: snapshot.streakBonusEnabled,
        streakMaxPoints: snapshot.streakBonusMaxPoints,
      ),
    );
    await dayHighlightSettingsRepo.save(
      DayHighlightSettingsSnapshot(enabled: snapshot.dayHighlightEnabled),
    );
    await previousDayLockSettingsRepo.save(
      PreviousDayLockSettingsSnapshot(
        enabled: snapshot.autoLockPreviousDaysEnabled,
      ),
    );
    await achievementsRepo.save(snapshot.achievements);
    await timerRepo.save(snapshot.timer);
    await reminderSettingsRepo.save(
      ReminderSettingsSnapshot(
        enabled: snapshot.eveningReminderEnabled,
        hour: snapshot.eveningReminderHour,
        minute: snapshot.eveningReminderMinute,
        moodNudgesEnabled: snapshot.moodNudgesEnabled,
        missesYouEnabled: snapshot.missesYouEnabled,
      ),
    );
    final imported = AppLanguage.tryParse(snapshot.language);
    if (imported != null) await languageRepo.save(imported.code);
  }

  Future<void> _loadLanguage() async {
    final saved = AppLanguage.tryParse(await languageRepo.load());
    languageChosen = saved != null;
    _applyLanguage(saved ?? AppLanguage.fromDevice(deviceLocale));
  }

  void _applyLanguage(AppLanguage next) {
    language = next;
    S.language = next;
  }

  /// Follow a device locale change unless a parent has already chosen.
  void applyDeviceLocale(Locale locale) {
    deviceLocale = locale;
    if (languageChosen) return;
    final next = AppLanguage.fromDevice(locale);
    if (next == language) return;
    _applyLanguage(next);
    notifyListeners();
    if (ready) unawaited(syncReminders());
  }

  Future<void> setLanguage(AppLanguage next) async {
    languageChosen = true;
    _applyLanguage(next);
    await languageRepo.save(next.code);
    if (ready) await syncReminders();
    notifyListeners();
  }

  Future<void> _ensureActivated() async {
    if (history.activatedOn != null) return;
    if (!onboardingComplete) return;
    history = history.withActivatedOn(todayStamp(now()));
    await historyRepo.save(history);
  }

  Future<void> _syncTodayHistory() {
    return _recordSnapshot(
      TaskSnapshot(day: _loadedDay ?? todayStamp(now()), tasks: tasks),
    );
  }

  Future<void> _recordSnapshot(TaskSnapshot snapshot) async {
    history = history.withDay(
      DayProgress.fromTasks(snapshot.day, snapshot.tasks),
    );
    await historyRepo.save(history);
  }

  Future<void> _persist() {
    final snapshot = TaskSnapshot(
      day: _loadedDay ?? todayStamp(now()),
      tasks: tasks,
    );
    days = {...days, snapshot.day: snapshot};
    return taskRepo.save(snapshot);
  }

  Future<void> _persistGoals() {
    return goalRepo.save(goals);
  }

  Future<void> _persistAchievements() {
    return achievementsRepo.save(achievements);
  }

  bool _isToday(String? day) {
    return day == null || day == todayStamp(now());
  }

  bool _mandatoryComplete(String? day) {
    final mandatory = [
      for (final task in tasksOn(day ?? todayStamp(now())))
        if (task.isMandatory) task,
    ];
    return mandatory.isNotEmpty && mandatory.every((task) => task.isVerified);
  }

  Future<int> _verifyAndCelebrate(List<String> taskIds, {String? day}) async {
    lastStreakBonus = 0;
    pendingHighlightDay = null;
    if (taskIds.isEmpty) return 0;
    var bonus = 0;
    for (final taskId in taskIds) {
      bonus = await _verifyOne(taskId, day: day);
    }
    if (celebrating && celebrateFor > Duration.zero && bonus == 0) {
      await Future<void>.delayed(celebrateFor);
    }
    celebrating = false;
    notifyListeners();
    return bonus;
  }

  Future<int> _verifyOne(String taskId, {String? day}) async {
    lastStreakBonus = 0;
    await ensureToday();
    if (day != null && !_isToday(day) && history.lockedOn(day)) return 0;
    final task = _taskOn(taskId, day);
    if (task == null || !task.isSubmitted) return 0;

    final wasComplete = _mandatoryComplete(day);
    await _awardPoints(amount: task.points, taskId: task.id);
    celebrating = _isToday(day);
    await _update(
      taskId,
      (item) => item.copyWith(status: TaskStatus.verified),
      day: day,
    );
    final bonus = await _maybeAwardCompletionBonus(
      day: day,
      wasComplete: wasComplete,
    );
    if (_isToday(day)) {
      await _recordAxo(AxoAction.verify);
      if (_mandatoryComplete(day)) await _recordAxo(AxoAction.allDone);
    }
    return bonus;
  }

  Future<int> _maybeAwardCompletionBonus({
    required String? day,
    required bool wasComplete,
  }) async {
    if (wasComplete || !_mandatoryComplete(day)) return 0;
    final stamp = day ?? todayStamp(now());
    if (history.bonusOn(stamp)) return 0;
    // Only ask when there is nothing written yet: the child may have added a
    // good thing from the home screen before finishing the last task.
    pendingHighlightDay = history.highlightOn(stamp) == null ? stamp : null;

    final base = completionBonusEnabled && completionBonusPoints > 0
        ? completionBonusPoints
        : 0;
    final streakPoints = _streakBonusFor(stamp);
    if (base == 0 && streakPoints == 0) return 0;

    if (base > 0) {
      await _awardPoints(amount: base, taskId: 'bonus:$stamp');
    }
    if (streakPoints > 0) {
      await _awardPoints(amount: streakPoints, taskId: 'streak:$stamp');
    }
    history = history.withBonusDay(stamp);
    await historyRepo.save(history);
    lastStreakBonus = streakPoints;
    notifyListeners();
    return base + streakPoints;
  }

  int _streakBonusFor(String stamp) {
    if (!streakBonusEnabled || streakBonusMaxPoints < 1) return 0;
    final days = history.currentStreak(stamp);
    if (days < 1) return 0;
    final raw = days * AppConfig.streakBonusPerDay;
    return raw < streakBonusMaxPoints ? raw : streakBonusMaxPoints;
  }

  HabitTask? _taskOn(String taskId, String? day) {
    for (final task in tasksOn(_isToday(day) ? todayStamp(now()) : day!)) {
      if (task.id == taskId) return task;
    }
    return null;
  }

  Future<void> _update(
    String taskId,
    HabitTask Function(HabitTask task) change, {
    String? day,
    bool ignoreLock = false,
  }) async {
    await ensureToday();
    if (!ignoreLock && day != null && !_isToday(day) && history.lockedOn(day)) {
      return;
    }
    if (_isToday(day)) {
      tasks = [
        for (final task in tasks)
          if (task.id == taskId) change(task) else task,
      ];
      await _persist();
      await _syncTodayHistory();
      await _syncEveningReminder();
      notifyListeners();
      _scheduleUpload();
      return;
    }
    final snapshot = days[day];
    if (snapshot == null) return;
    final updated = TaskSnapshot(
      day: snapshot.day,
      tasks: [
        for (final task in snapshot.tasks)
          if (task.id == taskId) change(task) else task,
      ],
    );
    days = {...days, updated.day: updated};
    await taskRepo.save(updated);
    await _recordSnapshot(updated);
    notifyListeners();
    _scheduleUpload();
  }
}
