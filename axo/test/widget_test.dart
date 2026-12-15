import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:app/config.dart';
import 'package:app/data/achievements.dart';
import 'package:app/data/app_language.dart';
import 'package:app/data/axo_api.dart';
import 'package:app/data/axo_state.dart';
import 'package:app/data/axo_sync_repository.dart';
import 'package:app/data/badges.dart';
import 'package:app/data/language_repository.dart';
import 'package:app/data/answer.dart';
import 'package:app/data/backup.dart';
import 'package:app/data/completion_bonus.dart';
import 'package:app/data/day_highlight_settings.dart';
import 'package:app/data/day_history_repository.dart';
import 'package:app/data/division_problem.dart';
import 'package:app/data/game_catalog.dart';
import 'package:app/data/game_limit.dart';
import 'package:app/data/game_plays.dart';
import 'package:app/data/game_recents.dart';
import 'package:app/data/game_round.dart';
import 'package:app/data/memory_deck.dart';
import 'package:app/data/shuffled_deck.dart';
import 'package:app/data/simon_sequence.dart';
import 'package:app/data/times_tables_problem.dart';
import 'package:app/data/goal_repository.dart';
import 'package:app/data/models.dart';
import 'package:app/data/onboarding_flags.dart';
import 'package:app/data/parent_auth.dart';
import 'package:app/data/points_repository.dart';
import 'package:app/data/reminder_settings.dart';
import 'package:app/data/reminders.dart';
import 'package:app/data/strikes_repository.dart';
import 'package:app/data/task_repository.dart';
import 'package:app/data/timer_repository.dart';
import 'package:app/data/today.dart';
import 'package:app/main.dart';
import 'package:app/screens/division_screen.dart';
import 'package:app/screens/games_screen.dart';
import 'package:app/screens/memory_screen.dart';
import 'package:app/screens/parent_settings_screen.dart';
import 'package:app/screens/simon_screen.dart';
import 'package:app/state/habit_scope.dart';
import 'package:app/state/habit_store.dart';
import 'package:app/strings.dart';
import 'package:app/theme.dart';
import 'package:app/widgets/badge_medallion.dart';
import 'package:app/widgets/answer_flash.dart';
import 'package:app/widgets/completion_bonus_dialog.dart';
import 'package:app/widgets/day_highlight_dialog.dart';
import 'package:app/widgets/axolotl_mascot.dart';
import 'package:app/widgets/backup_settings_sheet.dart';
import 'package:app/widgets/game_card.dart';
import 'package:app/widgets/game_input_body.dart';
import 'package:app/widgets/game_plays_banner.dart';
import 'package:app/widgets/game_scaffold.dart';
import 'package:app/widgets/task_tile.dart';
import 'package:app/widgets/game_setup_body.dart';
import 'package:app/widgets/task_icons.dart';
import 'package:app/widgets/timer_clock.dart';
import 'package:app/widgets/timer_run_overlay.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

HabitStore testStore({
  int points = 0,
  List<HabitTask> tasks = const [],
  List<RewardGoal> goals = const [],
  String? password = '4826',
  int strikes = 0,
  String? strikeDay,
  int penaltyPoints = AppConfig.defaultPenaltyPoints,
  bool gameLimitEnabled = AppConfig.defaultGameLimitEnabled,
  int rewardedPlays = AppConfig.rewardedPlays,
  int playLimitMinutes = AppConfig.playLimitMinutes,
  bool completionBonusEnabled = AppConfig.defaultCompletionBonusEnabled,
  int completionBonusPoints = AppConfig.defaultCompletionBonusPoints,
  bool streakBonusEnabled = AppConfig.defaultStreakBonusEnabled,
  int streakBonusMaxPoints = AppConfig.defaultStreakBonusMaxPoints,
  bool dayHighlightEnabled = AppConfig.defaultDayHighlightEnabled,
  GameRecentsRepository? gameRecents,
  AchievementsRepository? achievementsRepo,
  OnboardingFlags? onboardingFlags,
  DayHistory? history,
  TimerRepository? timerRepo,
  bool timerEnabled = AppConfig.defaultTimerEnabled,
  bool timerMusicMuted = AppConfig.defaultTimerMusicMuted,
  List<TimerSession> timerHistory = const [],
  TimerSession? activeTimer,
  ReminderSettingsRepository? reminderSettingsRepo,
  ReminderScheduler? reminders,
  AxoRepository? axoRepo,
  bool eveningReminderEnabled = AppConfig.defaultEveningReminderEnabled,
  int eveningReminderHour = AppConfig.defaultEveningReminderHour,
  int eveningReminderMinute = AppConfig.defaultEveningReminderMinute,
  DateTime Function()? now,
  PointsRepository? pointsRepo,
  AppLanguage? language,
  Locale? deviceLocale,
  AxoSyncRepository? syncRepo,
  AxoApi Function(Uri server)? apiFactory,
  Map<String, TaskSnapshot>? days,
}) {
  return HabitStore(
    pointsRepo: pointsRepo ?? InMemoryPointsRepository(points),
    taskRepo: InMemoryTaskRepository(
      TaskSnapshot(day: todayStamp(now?.call()), tasks: tasks),
      days: days,
      now: now,
    ),
    parentAuth: InMemoryParentAuth(password),
    gamePlays: InMemoryGamePlaysRepository(),
    gameRecents: gameRecents,
    achievementsRepo: achievementsRepo,
    onboardingFlags: onboardingFlags,
    goalRepo: InMemoryGoalRepository([...goals]),
    historyRepo: InMemoryDayHistoryRepository(history ?? const DayHistory()),
    strikesRepo: InMemoryStrikesRepository(
      StrikeSnapshot(
        count: strikes,
        day: strikeDay,
        penaltyPoints: penaltyPoints,
      ),
    ),
    axoRepo: axoRepo,
    gameLimitRepo: InMemoryGameLimitRepository(
      GameLimitSnapshot(
        enabled: gameLimitEnabled,
        rewardedPlays: rewardedPlays,
        playLimitMinutes: playLimitMinutes,
      ),
    ),
    completionBonusRepo: InMemoryCompletionBonusRepository(
      CompletionBonusSnapshot(
        enabled: completionBonusEnabled,
        points: completionBonusPoints,
        streakEnabled: streakBonusEnabled,
        streakMaxPoints: streakBonusMaxPoints,
      ),
    ),
    dayHighlightSettingsRepo: InMemoryDayHighlightSettingsRepository(
      DayHighlightSettingsSnapshot(enabled: dayHighlightEnabled),
    ),
    timerRepo:
        timerRepo ??
        InMemoryTimerRepository(
          TimerSnapshot(
            enabled: timerEnabled,
            musicMuted: timerMusicMuted,
            active: activeTimer,
            history: timerHistory,
          ),
        ),
    reminderSettingsRepo:
        reminderSettingsRepo ??
        InMemoryReminderSettingsRepository(
          ReminderSettingsSnapshot(
            enabled: eveningReminderEnabled,
            hour: eveningReminderHour,
            minute: eveningReminderMinute,
          ),
        ),
    reminders: reminders,
    languageRepo: InMemoryLanguageRepository(language?.code),
    syncRepo: syncRepo,
    apiFactory: apiFactory,
    deviceLocale: deviceLocale,
    celebrateFor: Duration.zero,
    now: now ?? DateTime.now,
  );
}

Future<void> openParentSetting(WidgetTester tester, Key key) async {
  final finder = find.byKey(key);
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> pumpParentSettings(WidgetTester tester, HabitStore store) async {
  await tester.pumpWidget(
    HabitScope(
      store: store,
      child: MaterialApp(
        theme: AppTheme.cute,
        home: const ParentSettingsScreen(),
      ),
    ),
  );
  await tester.pump();
}

class _FailingGoalRepository implements GoalRepository {
  _FailingGoalRepository(this._inner);

  final GoalRepository _inner;

  @override
  Future<List<RewardGoal>> load() => _inner.load();

  @override
  Future<void> save(List<RewardGoal> goals) async {
    throw StateError('goal save failed');
  }
}

/// Delays the all-done bonus award until [gate] completes, while letting
/// per-task awards through. Lets tests pump frames after the last task is
/// verified but before the bonus dialog is shown.
class _BonusGatedPointsRepository implements PointsRepository {
  _BonusGatedPointsRepository(this._inner, this._gate);

  final PointsRepository _inner;
  final Future<void> _gate;

  @override
  Future<int> fetchTotal() => _inner.fetchTotal();

  @override
  Future<int> award({required int amount, required String taskId}) async {
    if (taskId.startsWith('bonus:') || taskId.startsWith('streak:')) {
      await _gate;
    }
    return _inner.award(amount: amount, taskId: taskId);
  }

  @override
  Future<int> setTotal(int amount) => _inner.setTotal(amount);

  @override
  Future<int?> spend({required int amount, required String goalId}) =>
      _inner.spend(amount: amount, goalId: goalId);
}

void main() {
  test('answers match ignoring case and extra spaces', () {
    expect(answersMatch('  Cat  ', 'cat'), isTrue);
    expect(answersMatch('CAT', 'cat'), isTrue);
    expect(answersMatch('кіт', 'КІТ'), isTrue);
    expect(answersMatch('  Кіт', 'кіт'), isTrue);
    expect(answersMatch('dog', 'кіт'), isFalse);
    expect(answersMatch('   ', 'cat'), isFalse);
  });

  test('every spelling and translation picture has an icon', () {
    final files = [
      'assets/data/spelling_words.json',
      'assets/data/translations.json',
    ];
    for (final path in files) {
      final items = jsonDecode(File(path).readAsStringSync()) as List<dynamic>;
      for (final item in items) {
        final emoji = (item as Map<String, dynamic>)['emoji'] as String;
        expect(
          PictureIcons.knows(emoji),
          isTrue,
          reason: 'missing icon for $emoji in $path',
        );
      }
    }
  });

  test('device locale is used until a parent chooses', () async {
    addTearDown(() => S.language = AppLanguage.uk);
    final english = testStore(deviceLocale: const Locale('en', 'US'));
    await english.load();
    expect(english.language, AppLanguage.en);
    expect(english.languageChosen, isFalse);
    expect(S.hello, 'Hi!');
    expect(S.appName, 'Axo');

    english.applyDeviceLocale(const Locale('de'));
    expect(english.language, AppLanguage.uk);
    expect(S.hello, 'Привіт!');

    await english.setLanguage(AppLanguage.en);
    expect(english.languageChosen, isTrue);
    english.applyDeviceLocale(const Locale('uk'));
    expect(english.language, AppLanguage.en);
    expect(S.hello, 'Hi!');

    final saved = testStore(
      language: AppLanguage.uk,
      deviceLocale: const Locale('en'),
    );
    await saved.load();
    expect(saved.language, AppLanguage.uk);
    expect(saved.languageChosen, isTrue);
    S.language = AppLanguage.uk;
  });

  test('English pluralization', () {
    addTearDown(() => S.language = AppLanguage.uk);
    S.language = AppLanguage.en;
    expect(S.pointsWord(1), '1 point');
    expect(S.pointsWord(0), '0 points');
    expect(S.pointsWord(2), '2 points');
    expect(S.daysWord(1), '1 day');
    expect(S.daysWord(5), '5 days');
    expect(S.roundsWord(1), '1 round');
    expect(S.minutesWord(1), '1 minute');
    expect(S.minutesWord(15), '15 minutes');
    expect(S.recordsWord(1), '1 record');
    expect(S.recordsWord(2), '2 records');
    expect(S.streak(5), '5 days in a row');
    expect(S.strikesProgress(1, 3), '1 of 3');
    expect(S.revealedAnswer('4'), 'It was 4. ${S.keepGoing}');
    expect(
      S.revealedAnswer('cat', quoted: true),
      'It was "cat". ${S.keepGoing}',
    );
  });

  test('every seed task has an English title', () {
    final items = jsonDecode(
      File('assets/data/tasks.json').readAsStringSync(),
    ) as List<dynamic>;
    for (final item in items) {
      final map = item as Map<String, dynamic>;
      final title = map['titleEn'];
      expect(title, isA<String>(), reason: '${map['id']} is missing titleEn');
      expect((title as String).trim(), isNotEmpty);
    }
  });

  test('Ukrainian points pluralization', () {
    expect(S.pointsWord(1), '1 бал');
    expect(S.pointsWord(2), '2 бали');
    expect(S.pointsWord(5), '5 балів');
    expect(S.pointsWord(11), '11 балів');
    expect(S.pointsWord(21), '21 бал');
  });

  test('Ukrainian streak pluralization', () {
    expect(S.daysWord(1), '1 день');
    expect(S.daysWord(2), '2 дні');
    expect(S.daysWord(5), '5 днів');
    expect(S.daysWord(11), '11 днів');
    expect(S.daysWord(21), '21 день');
    expect(S.streak(5), '5 днів поспіль');
  });

  test('Ukrainian rounds and minutes pluralization', () {
    expect(S.roundsWord(1), '1 раунд');
    expect(S.roundsWord(2), '2 раунди');
    expect(S.roundsWord(5), '5 раундів');
    expect(S.minutesWord(1), '1 хвилина');
    expect(S.minutesWord(2), '2 хвилини');
    expect(S.minutesWord(15), '15 хвилин');
    expect(
      S.practiceOnly(5, 15),
      'Можна зіграти 5 раундів, далі 15 хвилин перерви. У раунді — 10 завдань.',
    );
  });

  test('onboarding is remembered after a reload', () async {
    final flags = InMemoryOnboardingFlags();
    final auth = InMemoryParentAuth();
    final points = InMemoryPointsRepository();
    final goals = InMemoryGoalRepository();

    Future<HabitStore> open() async {
      final store = HabitStore(
        pointsRepo: points,
        taskRepo: InMemoryTaskRepository(
          TaskSnapshot(day: todayStamp(), tasks: const []),
        ),
        parentAuth: auth,
        gamePlays: InMemoryGamePlaysRepository(),
        goalRepo: goals,
        historyRepo: InMemoryDayHistoryRepository(),
        onboardingFlags: flags,
        celebrateFor: Duration.zero,
      );
      await store.load();
      return store;
    }

    var store = await open();
    expect(store.needsOnboarding, isTrue);

    await store.completeOnboarding(
      password: 'mama',
      startingPoints: 40,
      goal: const RewardGoal(
        id: 'ice',
        title: 'Морозиво',
        cost: 50,
        icon: 'gift',
      ),
    );
    expect(store.needsOnboarding, isFalse);
    expect(store.totalPoints, 40);

    store = await open();
    expect(store.needsOnboarding, isFalse);
    expect(store.parentPassword, 'mama');
    expect(store.totalPoints, 40);
    expect(store.goals.single.title, 'Морозиво');
  });

  test('submit waits for parent before awarding points', () async {
    final store = testStore(
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
      ],
    );
    await store.load();

    await store.submit('bed');
    expect(store.tasks.first.isSubmitted, isTrue);
    expect(store.totalPoints, 0);
    expect(store.todayEarnedPoints, 0);
    expect(store.todayPossiblePoints, 10);

    await store.verify('bed');
    expect(store.tasks.first.isVerified, isTrue);
    expect(store.totalPoints, 21);
    expect(store.todayEarnedPoints, 10);
    expect(store.todayPossiblePoints, 10);
  });

  test(
    'completion bonus is awarded when the last mandatory task is verified',
    () async {
      final store = testStore(
        tasks: const [
          HabitTask(id: 'a', title: 'Перше', points: 5, icon: 'star'),
          HabitTask(id: 'b', title: 'Друге', points: 5, icon: 'bed'),
          HabitTask(
            id: 'help',
            title: 'Допомогти',
            points: 8,
            icon: 'star',
            optional: true,
          ),
        ],
      );
      await store.load();

      await store.submit('a');
      expect(await store.verify('a'), 0);
      expect(store.totalPoints, 5);

      await store.submit('help');
      expect(await store.verify('help'), 0);
      expect(store.totalPoints, 13);

      await store.submit('b');
      expect(await store.verify('b'), 11);
      expect(store.lastStreakBonus, 1);
      expect(store.pendingHighlightDay, todayStamp());
      expect(store.totalPoints, 29);
    },
  );

  test('completion bonus can be disabled or resized', () async {
    final store = testStore(
      completionBonusEnabled: false,
      completionBonusPoints: 25,
      streakBonusEnabled: false,
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
      ],
    );
    await store.load();
    await store.submit('bed');
    expect(await store.verify('bed'), 0);
    expect(store.totalPoints, 10);

    await store.setCompletionBonus(enabled: true, points: 25);
    expect(store.completionBonusEnabled, isTrue);
    expect(store.completionBonusPoints, 25);

    final again = testStore(
      completionBonusEnabled: true,
      completionBonusPoints: 25,
      streakBonusEnabled: false,
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
      ],
    );
    await again.load();
    await again.submit('bed');
    expect(await again.verify('bed'), 25);
    expect(again.totalPoints, 35);

    await again.setCompletionBonus(enabled: false);
    expect(again.completionBonusEnabled, isFalse);
    await again.setCompletionBonus(points: 0);
    expect(again.completionBonusPoints, 25);
    await again.setCompletionBonus(streakMaxPoints: 0);
    expect(again.streakBonusMaxPoints, AppConfig.defaultStreakBonusMaxPoints);
  });

  test('streak bonus is one point per day and stays within the cap', () async {
    final clock = DateTime(2026, 8, 28);
    final store = testStore(
      now: () => clock,
      completionBonusEnabled: false,
      streakBonusMaxPoints: 3,
      history: const DayHistory(
        days: {
          '2026-08-25': DayProgress(day: '2026-08-25', completed: 1, total: 1),
          '2026-08-26': DayProgress(day: '2026-08-26', completed: 1, total: 1),
          '2026-08-27': DayProgress(day: '2026-08-27', completed: 1, total: 1),
        },
      ),
      tasks: const [
        HabitTask(id: 'bed', title: 'Ліжко', points: 10, icon: 'bed'),
      ],
    );
    await store.load();
    expect(store.streak, 3);

    await store.submit('bed');
    expect(await store.verify('bed'), 3);
    expect(store.streak, 4);
    expect(store.lastStreakBonus, 3);
    expect(store.totalPoints, 13);
    expect(store.history.bonusOn('2026-08-28'), isTrue);
    expect(S.streakBonusAwarded(3), '+3 бали за серію');
  });

  test('daily and streak bonuses add when both are on', () async {
    final clock = DateTime(2026, 8, 27);
    final store = testStore(
      now: () => clock,
      history: const DayHistory(
        days: {
          '2026-08-25': DayProgress(day: '2026-08-25', completed: 1, total: 1),
          '2026-08-26': DayProgress(day: '2026-08-26', completed: 1, total: 1),
        },
      ),
      tasks: const [
        HabitTask(id: 'bed', title: 'Ліжко', points: 10, icon: 'bed'),
      ],
    );
    await store.load();
    await store.submit('bed');
    expect(await store.verify('bed'), 13);
    expect(store.lastStreakBonus, 3);
    expect(store.totalPoints, 23);
  });

  test('streak bonus is awarded when the daily bonus is off or zero', () async {
    final off = testStore(
      completionBonusEnabled: false,
      tasks: const [
        HabitTask(id: 'bed', title: 'Ліжко', points: 10, icon: 'bed'),
      ],
    );
    await off.load();
    await off.submit('bed');
    expect(await off.verify('bed'), 1);
    expect(off.lastStreakBonus, 1);
    expect(off.totalPoints, 11);
    expect(off.history.bonusOn(todayStamp()), isTrue);

    final zero = testStore(
      tasks: const [
        HabitTask(id: 'bed', title: 'Ліжко', points: 10, icon: 'bed'),
      ],
    );
    await zero.load();
    zero.completionBonusPoints = 0;
    await zero.submit('bed');
    expect(await zero.verify('bed'), 1);
    expect(zero.lastStreakBonus, 1);
    expect(zero.totalPoints, 11);
  });

  test('daily bonus is awarded when the streak bonus is off or zero', () async {
    final off = testStore(
      streakBonusEnabled: false,
      tasks: const [
        HabitTask(id: 'bed', title: 'Ліжко', points: 10, icon: 'bed'),
      ],
    );
    await off.load();
    await off.submit('bed');
    expect(await off.verify('bed'), 10);
    expect(off.lastStreakBonus, 0);
    expect(off.totalPoints, 20);

    final zero = testStore(
      tasks: const [
        HabitTask(id: 'bed', title: 'Ліжко', points: 10, icon: 'bed'),
      ],
    );
    await zero.load();
    zero.streakBonusMaxPoints = 0;
    await zero.submit('bed');
    expect(await zero.verify('bed'), 10);
    expect(zero.lastStreakBonus, 0);
    expect(zero.totalPoints, 20);
  });

  test(
    'no all-done bonus when daily and streak bonuses are both off',
    () async {
      final store = testStore(
        completionBonusEnabled: false,
        streakBonusEnabled: false,
        tasks: const [
          HabitTask(id: 'bed', title: 'Ліжко', points: 10, icon: 'bed'),
        ],
      );
      await store.load();
      await store.submit('bed');
      expect(await store.verify('bed'), 0);
      expect(store.lastStreakBonus, 0);
      expect(store.pendingHighlightDay, todayStamp());
      expect(store.totalPoints, 10);
      expect(store.history.bonusOn(todayStamp()), isFalse);
      expect(
        S.completionBonusSummary(
          enabled: false,
          points: 10,
          streakEnabled: false,
          streakMax: 20,
        ),
        S.off,
      );
    },
  );

  test('today task points count verified against the full list', () async {
    final store = testStore(
      tasks: const [
        HabitTask(
          id: 'bed',
          title: 'Застелити ліжко',
          points: 10,
          icon: 'bed',
          status: TaskStatus.verified,
        ),
        HabitTask(id: 'teeth', title: 'Зуби', points: 15, icon: 'hygiene'),
      ],
    );
    await store.load();

    expect(store.todayEarnedPoints, 10);
    expect(store.todayPossiblePoints, 25);
    expect(S.todayTaskPoints(10, 25), '10 / 25 балів');
  });

  test(
    'verifySubmittedDaily awards every waiting mandatory task once',
    () async {
      final store = testStore(
        tasks: const [
          HabitTask(
            id: 'a',
            title: 'Перше',
            points: 5,
            icon: 'star',
            status: TaskStatus.submitted,
          ),
          HabitTask(id: 'b', title: 'Друге', points: 7, icon: 'bed'),
          HabitTask(
            id: 'c',
            title: 'Третє',
            points: 4,
            icon: 'food',
            status: TaskStatus.submitted,
          ),
          HabitTask(
            id: 'help',
            title: 'Допомогти',
            points: 8,
            icon: 'star',
            optional: true,
            status: TaskStatus.submitted,
          ),
        ],
      );
      await store.load();

      expect(await store.verifySubmittedDaily(), 0);
      expect(store.tasks.map((task) => task.status), [
        TaskStatus.verified,
        TaskStatus.pending,
        TaskStatus.verified,
        TaskStatus.submitted,
      ]);
      expect(store.totalPoints, 9);
    },
  );

  test(
    'verifySubmittedDaily awards the completion bonus when the day is done',
    () async {
      final store = testStore(
        tasks: const [
          HabitTask(
            id: 'a',
            title: 'Перше',
            points: 5,
            icon: 'star',
            status: TaskStatus.submitted,
          ),
          HabitTask(
            id: 'b',
            title: 'Друге',
            points: 5,
            icon: 'bed',
            status: TaskStatus.submitted,
          ),
        ],
      );
      await store.load();

      expect(await store.verifySubmittedDaily(), 11);
      expect(store.lastStreakBonus, 1);
      expect(store.tasks.every((task) => task.isVerified), isTrue);
      expect(store.totalPoints, 21);
    },
  );

  test('rejecting a task does not award points', () async {
    final store = testStore(
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
      ],
    );
    await store.load();
    await store.submit('bed');
    await store.reject('bed');
    expect(store.tasks.first.isPending, isTrue);
    expect(store.totalPoints, 0);
  });

  test('parent can reorder daily tasks', () async {
    final store = testStore(
      tasks: const [
        HabitTask(id: 'a', title: 'Перше', points: 5, icon: 'star'),
        HabitTask(id: 'b', title: 'Друге', points: 5, icon: 'bed'),
        HabitTask(id: 'c', title: 'Третє', points: 5, icon: 'food'),
      ],
    );
    await store.load();
    await store.reorderTasks(0, 1);
    expect(store.tasks.map((task) => task.id), ['b', 'a', 'c']);
    await store.reorderTasks(2, 0);
    expect(store.tasks.map((task) => task.id), ['c', 'b', 'a']);
  });

  test('today-only extras stay off the daily list', () async {
    final store = testStore(
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
      ],
    );
    await store.load();
    await store.upsertTask(
      const HabitTask(
        id: 'park',
        title: 'Прогулянка',
        points: 15,
        icon: 'walk',
        todayOnly: true,
        optional: true,
      ),
    );
    expect(store.tasks.map((task) => task.id), ['bed', 'park']);
    expect(store.dailyTasks.map((task) => task.id), ['bed']);

    await store.upsertTask(
      const HabitTask(id: 'teeth', title: 'Зуби', points: 5, icon: 'hygiene'),
    );
    expect(store.tasks.map((task) => task.id), ['bed', 'teeth', 'park']);
    expect(store.dailyTasks.map((task) => task.id), ['bed', 'teeth']);

    await store.reorderDailyTasks(0, 1);
    expect(store.dailyTasks.map((task) => task.id), ['teeth', 'bed']);
    expect(store.tasks.map((task) => task.id), ['teeth', 'bed', 'park']);
  });

  test('optional daily tasks stay off the mandatory list', () async {
    final store = testStore(
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
      ],
    );
    await store.load();
    await store.upsertTask(
      const HabitTask(
        id: 'help',
        title: 'Допомогти',
        points: 8,
        icon: 'star',
        optional: true,
      ),
    );
    await store.upsertTask(
      const HabitTask(
        id: 'park',
        title: 'Прогулянка',
        points: 15,
        icon: 'walk',
        todayOnly: true,
        optional: true,
      ),
    );

    expect(store.tasks.map((task) => task.id), ['bed', 'help', 'park']);
    expect(store.dailyTasks.map((task) => task.id), ['bed']);
    expect(store.dailyOptionalTasks.map((task) => task.id), ['help']);
    expect(store.extraTasks.map((task) => task.id), ['help', 'park']);
    expect(store.todayPossiblePoints, 10);
    expect(store.extraPossiblePoints, 23);
    expect(store.pendingCount, 1);

    await store.upsertTask(
      const HabitTask(id: 'teeth', title: 'Зуби', points: 5, icon: 'hygiene'),
    );
    expect(store.tasks.map((task) => task.id), [
      'bed',
      'teeth',
      'help',
      'park',
    ]);

    await store.reorderDailyOptionalTasks(0, 0);
    await store.upsertTask(
      const HabitTask(
        id: 'read',
        title: 'Почитати',
        points: 5,
        icon: 'book',
        optional: true,
      ),
    );
    expect(store.dailyOptionalTasks.map((task) => task.id), ['help', 'read']);
    await store.reorderDailyOptionalTasks(0, 1);
    expect(store.dailyOptionalTasks.map((task) => task.id), ['read', 'help']);
    expect(store.dailyTasks.map((task) => task.id), ['bed', 'teeth']);
    expect(store.tasks.map((task) => task.id), [
      'bed',
      'teeth',
      'read',
      'help',
      'park',
    ]);
  });

  test('legacy json without optional is mandatory', () {
    final task = HabitTask.fromJson({
      'id': 'bed',
      'title': 'Застелити ліжко',
      'points': 10,
      'icon': 'bed',
      'status': 'pending',
      'todayOnly': false,
    });
    expect(task.optional, isFalse);
    expect(task.isMandatory, isTrue);
    expect(task.toJson()['optional'], isFalse);
  });

  test('task weekdays default to every day and ignore junk', () {
    final task = HabitTask.fromJson({
      'id': 'bed',
      'title': 'Застелити ліжко',
      'points': 10,
      'icon': 'bed',
    });
    expect(task.weekdays, isEmpty);
    expect(task.showsOn(DateTime(2026, 9, 5)), isTrue);

    final junk = HabitTask.fromJson({
      'id': 'bed',
      'title': 'Застелити ліжко',
      'points': 10,
      'icon': 'bed',
      'weekdays': [9, 0, 6.0, '3', 7],
    });
    expect(junk.weekdays, [DateTime.saturday, DateTime.sunday]);
    expect(junk.showsOn(DateTime(2026, 9, 5)), isTrue);
    expect(junk.showsOn(DateTime(2026, 9, 7)), isFalse);
    expect(junk.toJson()['weekdays'], [6, 7]);
  });

  test('goals can be saved, reordered, and spent', () async {
    final store = testStore(
      points: 80,
      goals: const [
        RewardGoal(id: 'ice', title: 'Морозиво', cost: 50, icon: 'gift'),
        RewardGoal(id: 'park', title: 'Парк', cost: 100, icon: 'walk'),
      ],
    );
    await store.load();
    expect(
      store.goals.singleWhere((goal) => goal.id == 'ice').canAfford(80),
      isTrue,
    );
    expect(
      store.goals.singleWhere((goal) => goal.id == 'park').canAfford(80),
      isFalse,
    );

    await store.reorderGoals(0, 1);
    expect(store.goals.map((goal) => goal.id), ['park', 'ice']);

    expect(await store.spendGoal('ice'), isTrue);
    expect(store.totalPoints, 30);
    expect(store.activeGoals.map((goal) => goal.id), ['park']);
    expect(store.completedGoals.single.id, 'ice');
    expect(store.completedGoals.single.isCompleted, isTrue);
    expect(store.completedGoals.single.completedOn, todayStamp(store.now()));
    expect(store.goals, hasLength(2));

    expect(await store.spendGoal('ice'), isFalse);
    expect(await store.spendGoal('park'), isFalse);
    expect(store.totalPoints, 30);
    expect(store.activeGoals, hasLength(1));
  });

  test('goal redemption date is normalized to a day stamp', () {
    final parsed = RewardGoal.fromJson({
      'id': 'ice',
      'title': 'Морозиво',
      'cost': 50,
      'icon': 'gift',
      'completedOn': '2026-08-29T10:00:00.000',
    });
    expect(parsed.completedOn, '2026-08-29');
    expect(parsed.toJson()['completedOn'], '2026-08-29');

    const legacy = RewardGoal(
      id: 'park',
      title: 'Парк',
      cost: 100,
      icon: 'walk',
      completedOn: '2026-08-29T10:00:00.000',
    );
    expect(legacy.toJson()['completedOn'], '2026-08-29');
  });

  test('export backup has family data and omits the parent password', () async {
    final store = testStore(
      points: 40,
      password: 'secret-pass',
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
      ],
      goals: const [
        RewardGoal(
          id: 'ice',
          title: 'Морозиво',
          cost: 50,
          icon: 'gift',
          completedOn: '2026-08-29T10:00:00.000',
        ),
      ],
    );
    await store.load();

    final snapshot = store.exportBackup();
    expect(snapshot.fileName, startsWith('axo-'));
    expect(snapshot.fileName, endsWith('.json'));

    final json = snapshot.toJson();
    expect(json['app'], BackupSnapshot.appId);
    expect(json['format'], BackupSnapshot.format);
    expect(json['data']['points'], 40);
    expect(json['data']['onboardingComplete'], isTrue);
    expect((json['data']['tasks'] as Map)['tasks'], isNotEmpty);
    expect(json['data']['taskDays'], isA<Map<String, dynamic>>());
    expect((json['data']['taskDays'] as Map).values, isNotEmpty);
    expect((json['data']['goals'] as List).single['completedOn'], isNotNull);
    expect(json['data']['history'], isA<Map<String, dynamic>>());
    expect(json['data']['gamePlays'], isA<Map<String, dynamic>>());
    expect(json['data']['strikes'], 0);
    expect(json['data']['penaltyPoints'], AppConfig.defaultPenaltyPoints);
    expect(json['data']['gameLimitEnabled'], AppConfig.defaultGameLimitEnabled);
    expect(json['data']['rewardedPlays'], AppConfig.rewardedPlays);
    expect(json['data']['playLimitMinutes'], AppConfig.playLimitMinutes);
    expect(
      json['data']['completionBonusEnabled'],
      AppConfig.defaultCompletionBonusEnabled,
    );
    expect(
      json['data']['completionBonusPoints'],
      AppConfig.defaultCompletionBonusPoints,
    );
    expect(
      json['data']['streakBonusEnabled'],
      AppConfig.defaultStreakBonusEnabled,
    );
    expect(
      json['data']['streakBonusMaxPoints'],
      AppConfig.defaultStreakBonusMaxPoints,
    );
    expect(
      json['data']['dayHighlightEnabled'],
      AppConfig.defaultDayHighlightEnabled,
    );
    expect(json['data']['language'], 'uk');

    final encoded = snapshot.encode();
    expect(encoded.contains('secret-pass'), isFalse);
    expect(encoded.contains('parent_password'), isFalse);

    final restored = BackupSnapshot.fromJson(
      jsonDecode(encoded) as Map<String, dynamic>,
    );
    expect(restored.points, 40);
    expect(restored.tasks.tasks.single.id, 'bed');
    expect(restored.taskDays.values.single.tasks.single.id, 'bed');
    expect(restored.tasks.tasks.single.optional, isFalse);
    expect(restored.goals.single.isCompleted, isTrue);
    expect(restored.onboardingComplete, isTrue);

    expect(
      () => BackupSnapshot.fromJson({
        'app': 'axo',
        'format': BackupSnapshot.format + 1,
        'exportedAt': '2026-08-29T00:00:00.000Z',
        'data': <String, dynamic>{},
      }),
      throwsFormatException,
    );
  });

  test(
    'import restores family data but keeps tasks the phone already has',
    () async {
      final source = testStore(
        points: 40,
        password: 'secret-pass',
        tasks: const [
          HabitTask(
            id: 'bed',
            title: 'Застелити ліжко',
            points: 10,
            icon: 'bed',
          ),
        ],
        goals: const [
          RewardGoal(
            id: 'ice',
            title: 'Морозиво',
            cost: 50,
            icon: 'gift',
            completedOn: '2026-08-29T10:00:00.000',
          ),
        ],
      );
      await source.load();
      await source.tryAwardGamePlay(AppConfig.timesTablesGame, points: 3);
      final snapshot = source.exportBackup();

      final target = testStore(
        points: 99,
        password: 'keep-me',
        tasks: const [
          HabitTask(id: 'other', title: 'Інше', points: 5, icon: 'star'),
        ],
        goals: const [
          RewardGoal(id: 'park', title: 'Парк', cost: 100, icon: 'walk'),
        ],
      );
      await target.load();
      await target.importBackup(snapshot);

      expect(target.parentPassword, 'keep-me');
      expect(target.totalPoints, 43);
      // Import adds the file's tasks to the day instead of replacing it, so the
      // task the phone already had is still there, in front.
      expect(target.tasks.map((task) => task.id), ['other', 'bed']);
      expect(target.goals.single.id, 'ice');
      expect(target.goals.single.isCompleted, isTrue);
      expect(target.playsUsed(AppConfig.timesTablesGame), 1);
      expect(target.onboardingComplete, isTrue);
      expect(target.strikes, 0);
      expect(target.penaltyPoints, AppConfig.defaultPenaltyPoints);
      expect(target.gameLimitEnabled, AppConfig.defaultGameLimitEnabled);
      expect(target.rewardedPlays, AppConfig.rewardedPlays);
      expect(target.playLimitMinutes, AppConfig.playLimitMinutes);
      expect(
        target.completionBonusEnabled,
        AppConfig.defaultCompletionBonusEnabled,
      );
      expect(
        target.completionBonusPoints,
        AppConfig.defaultCompletionBonusPoints,
      );
      expect(target.streakBonusEnabled, AppConfig.defaultStreakBonusEnabled);
      expect(
        target.streakBonusMaxPoints,
        AppConfig.defaultStreakBonusMaxPoints,
      );
    },
  );

  test(
    'backup keeps optional flags and imports old files without them',
    () async {
      final source = testStore(
        tasks: const [
          HabitTask(
            id: 'bed',
            title: 'Застелити ліжко',
            points: 10,
            icon: 'bed',
          ),
          HabitTask(
            id: 'help',
            title: 'Допомогти',
            points: 8,
            icon: 'star',
            optional: true,
          ),
        ],
      );
      await source.load();
      final encoded = source.exportBackup().encode();
      expect(encoded.contains('"optional": true'), isTrue);

      final restored = BackupSnapshot.fromJson(
        jsonDecode(encoded) as Map<String, dynamic>,
      );
      expect(restored.tasks.tasks.map((task) => task.optional), [false, true]);

      final legacy = BackupSnapshot.fromJson({
        'app': 'axo',
        'format': 1,
        'exportedAt': '2026-08-29T00:00:00.000Z',
        'data': {
          'points': 0,
          'onboardingComplete': true,
          'tasks': {
            'day': '2026-08-29',
            'tasks': [
              {
                'id': 'bed',
                'title': 'Застелити ліжко',
                'points': 10,
                'icon': 'bed',
                'status': 'pending',
                'todayOnly': false,
              },
            ],
          },
          'goals': <Map<String, dynamic>>[],
          'history': <String, dynamic>{},
          'gamePlays': {'day': '2026-08-29', 'counts': <String, dynamic>{}},
        },
      });
      expect(legacy.tasks.tasks.single.optional, isFalse);
      expect(legacy.taskDays.keys, ['2026-08-29']);
    },
  );

  test('backup keeps task weekdays and old files stay daily', () async {
    final source = testStore(
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
        HabitTask(
          id: 'homework',
          title: 'Домашнє завдання',
          points: 20,
          icon: 'homework',
          weekdays: [DateTime.saturday, DateTime.sunday],
        ),
      ],
    );
    await source.load();

    final encoded = source.exportBackup().encode();
    expect(encoded.contains('weekdays'), isTrue);

    final restored = BackupSnapshot.fromJson(
      jsonDecode(encoded) as Map<String, dynamic>,
    );
    expect(restored.tasks.tasks.map((task) => task.weekdays), [
      const <int>[],
      const [DateTime.saturday, DateTime.sunday],
    ]);

    final target = testStore(
      tasks: const [
        HabitTask(id: 'other', title: 'Інше', points: 5, icon: 'star'),
      ],
    );
    await target.load();
    await target.importBackup(restored);
    // The file's tasks join the day the phone already has: import never drops
    // a task, so the phone's own one keeps its place in front.
    expect(target.dailyTasks.map((task) => task.id), [
      'other',
      'bed',
      'homework',
    ]);
    expect(target.dailyTasks.map((task) => task.weekdays), [
      const <int>[],
      const <int>[],
      const [DateTime.saturday, DateTime.sunday],
    ]);
  });

  test('a new day resets progress but keeps the task list', () async {
    final memory = <String, String>{};
    final verified = const HabitTask(
      id: 'bed',
      title: 'Застелити ліжко',
      points: 10,
      icon: 'bed',
      status: TaskStatus.verified,
    );
    memory['tasks_snapshot'] = jsonEncode(
      TaskSnapshot(day: '2026-08-26', tasks: [verified]).toJson(),
    );

    final repo = LocalTaskRepository(
      (key) async => memory[key],
      (key, value) async => memory[key] = value,
      now: () => DateTime(2026, 8, 27),
    );

    final loaded = await repo.loadToday();
    expect(loaded.current.day, '2026-08-27');
    expect(loaded.current.tasks.single.title, 'Застелити ліжко');
    expect(loaded.current.tasks.single.isPending, isTrue);
    expect(loaded.previous?.day, '2026-08-26');
    expect(loaded.previous?.tasks.single.isVerified, isTrue);
    expect((await repo.loadDay('2026-08-26'))?.tasks.single.isVerified, isTrue);
  });

  test('today-only tasks disappear the next day', () async {
    final memory = <String, String>{};
    memory['tasks_snapshot'] = jsonEncode(
      TaskSnapshot(
        day: '2026-08-26',
        tasks: const [
          HabitTask(
            id: 'bed',
            title: 'Застелити ліжко',
            points: 10,
            icon: 'bed',
            status: TaskStatus.verified,
          ),
          HabitTask(
            id: 'park',
            title: 'Прогулянка',
            points: 15,
            icon: 'walk',
            todayOnly: true,
            status: TaskStatus.verified,
          ),
        ],
      ).toJson(),
    );

    final repo = LocalTaskRepository(
      (key) async => memory[key],
      (key, value) async => memory[key] = value,
      now: () => DateTime(2026, 8, 27),
    );

    final loaded = await repo.loadToday();
    expect(loaded.current.tasks, hasLength(1));
    expect(loaded.current.tasks.single.id, 'bed');
    expect(loaded.current.tasks.single.isPending, isTrue);
    expect(loaded.previous?.tasks, hasLength(2));
  });

  test('optional daily tasks reset the next day', () async {
    final memory = <String, String>{};
    memory['tasks_snapshot'] = jsonEncode(
      TaskSnapshot(
        day: '2026-08-26',
        tasks: const [
          HabitTask(
            id: 'bed',
            title: 'Застелити ліжко',
            points: 10,
            icon: 'bed',
            status: TaskStatus.verified,
          ),
          HabitTask(
            id: 'help',
            title: 'Допомогти',
            points: 8,
            icon: 'star',
            optional: true,
            status: TaskStatus.verified,
          ),
          HabitTask(
            id: 'park',
            title: 'Прогулянка',
            points: 15,
            icon: 'walk',
            todayOnly: true,
            optional: true,
            status: TaskStatus.verified,
          ),
        ],
      ).toJson(),
    );

    final repo = LocalTaskRepository(
      (key) async => memory[key],
      (key, value) async => memory[key] = value,
      now: () => DateTime(2026, 8, 27),
    );

    final loaded = await repo.loadToday();
    expect(loaded.current.tasks.map((task) => task.id), ['bed', 'help']);
    expect(loaded.current.tasks.every((task) => task.isPending), isTrue);
    expect(loaded.current.tasks.last.optional, isTrue);
    expect(loaded.previous?.tasks, hasLength(3));
  });

  test('yesterday progress is saved when the day rolls over', () async {
    final memory = <String, String>{};
    final tasks = [
      const HabitTask(
        id: 'bed',
        title: 'Застелити ліжко',
        points: 10,
        icon: 'bed',
        status: TaskStatus.verified,
      ),
      const HabitTask(
        id: 'teeth',
        title: 'Зуби',
        points: 10,
        icon: 'hygiene',
        status: TaskStatus.pending,
      ),
    ];
    memory['tasks_snapshot'] = jsonEncode(
      TaskSnapshot(day: '2026-08-26', tasks: tasks).toJson(),
    );
    final clock = DateTime(2026, 8, 27);
    final store = HabitStore(
      pointsRepo: InMemoryPointsRepository(),
      taskRepo: LocalTaskRepository(
        (key) async => memory[key],
        (key, value) async => memory[key] = value,
        now: () => clock,
      ),
      parentAuth: InMemoryParentAuth('mama'),
      gamePlays: InMemoryGamePlaysRepository(),
      goalRepo: InMemoryGoalRepository(),
      historyRepo: InMemoryDayHistoryRepository(),
      celebrateFor: Duration.zero,
      now: () => clock,
    );
    await store.load();

    final yesterday = store.progressFor('2026-08-26')!;
    expect(yesterday.completed, 1);
    expect(yesterday.total, 2);
    expect(yesterday.isPartial, isTrue);
    expect(store.history.activatedOn, '2026-08-27');
    expect(store.tasks.every((task) => task.isPending), isTrue);
  });

  test('a live store rolls tasks when the day changes', () async {
    var clock = DateTime(2026, 8, 26, 22);
    final store = testStore(
      now: () => clock,
      tasks: const [
        HabitTask(
          id: 'bed',
          title: 'Застелити ліжко',
          points: 10,
          icon: 'bed',
          status: TaskStatus.verified,
        ),
        HabitTask(
          id: 'park',
          title: 'Прогулянка',
          points: 15,
          icon: 'walk',
          todayOnly: true,
          status: TaskStatus.verified,
        ),
      ],
    );
    await store.load();
    expect(store.tasks.map((task) => task.id), ['bed', 'park']);
    expect(store.tasks.first.isVerified, isTrue);

    clock = DateTime(2026, 8, 27, 8);
    await store.ensureToday();

    expect(store.tasks.map((task) => task.id), ['bed']);
    expect(store.tasks.single.isPending, isTrue);
    expect(store.progressFor('2026-08-26')?.completed, 2);
    expect(store.progressFor('2026-08-26')?.total, 2);
    expect(store.todayDailyTasks.single.isPending, isTrue);
  });

  test('reset today rolls tasks as if it were a new day', () async {
    final clock = DateTime(2026, 8, 26, 16);
    final store = testStore(
      points: 40,
      strikes: 3,
      strikeDay: '2026-08-26',
      now: () => clock,
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
        HabitTask(
          id: 'park',
          title: 'Прогулянка',
          points: 15,
          icon: 'walk',
          todayOnly: true,
          optional: true,
        ),
      ],
    );
    await store.load();
    await store.tryAwardGamePlay('english');
    await store.submit('bed');
    expect(await store.verify('bed'), 11);
    expect(store.history.bonusOn('2026-08-26'), isTrue);
    expect(store.windowUsed, 1);
    expect(store.totalPoints, 66);

    await store.resetToday();

    expect(store.tasks.map((task) => task.id), ['bed']);
    expect(store.tasks.single.isPending, isTrue);
    expect(store.progressFor('2026-08-26')?.completed, 0);
    expect(store.progressFor('2026-08-26')?.total, 1);
    expect(store.history.bonusOn('2026-08-26'), isFalse);
    expect(store.windowUsed, 0);
    expect(store.playsUsed('english'), 0);
    expect(store.strikes, 0);
    expect(store.totalPoints, 66);

    await store.submit('bed');
    expect(await store.verify('bed'), 11);
    expect(store.totalPoints, 87);
    expect(store.history.bonusOn('2026-08-26'), isTrue);
  });

  test('mutating after midnight rolls first and keeps yesterday', () async {
    var clock = DateTime(2026, 8, 26, 23);
    final store = testStore(
      now: () => clock,
      tasks: const [
        HabitTask(
          id: 'bed',
          title: 'Застелити ліжко',
          points: 10,
          icon: 'bed',
          status: TaskStatus.verified,
        ),
        HabitTask(
          id: 'park',
          title: 'Прогулянка',
          points: 15,
          icon: 'walk',
          todayOnly: true,
        ),
      ],
    );
    await store.load();

    clock = DateTime(2026, 8, 27, 0, 1);
    await store.submit('bed');

    expect(store.tasks.map((task) => task.id), ['bed']);
    expect(store.tasks.single.isSubmitted, isTrue);
    expect(
      store.days['2026-08-26']!.tasks
          .singleWhere((task) => task.id == 'bed')
          .isVerified,
      isTrue,
    );
    expect(
      store.days['2026-08-26']!.tasks.any((task) => task.id == 'park'),
      isTrue,
    );
    expect(store.progressFor('2026-08-26')?.completed, 1);
  });

  test('verifying tasks fills today progress from none to full', () async {
    final store = testStore(
      tasks: const [
        HabitTask(id: 'a', title: 'Перше', points: 5, icon: 'star'),
        HabitTask(id: 'b', title: 'Друге', points: 5, icon: 'bed'),
      ],
    );
    await store.load();
    expect(store.progressFor(todayStamp())?.completed, 0);
    expect(store.progressFor(todayStamp())?.isFull, isFalse);

    await store.submit('a');
    await store.verify('a');
    expect(store.progressFor(todayStamp())?.isPartial, isTrue);

    await store.submit('b');
    await store.verify('b');
    expect(store.progressFor(todayStamp())?.isFull, isTrue);
    expect(store.progressFor(todayStamp())?.completed, 2);
  });

  test('optional tasks do not affect calendar completion', () async {
    final store = testStore(
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
        HabitTask(
          id: 'help',
          title: 'Допомогти вдома',
          points: 8,
          icon: 'star',
          optional: true,
        ),
        HabitTask(
          id: 'park',
          title: 'Прогулянка',
          points: 15,
          icon: 'walk',
          todayOnly: true,
          optional: true,
        ),
      ],
    );
    await store.load();
    expect(store.progressFor(todayStamp())?.total, 1);
    expect(store.progressFor(todayStamp())?.completed, 0);
    expect(store.progressFor(todayStamp())?.isFull, isFalse);
    expect(store.progressFor(todayStamp())?.isPartial, isFalse);

    await store.submit('help');
    await store.verify('help');
    expect(store.progressFor(todayStamp())?.completed, 0);
    expect(store.progressFor(todayStamp())?.isFull, isFalse);
    expect(store.progressFor(todayStamp())?.isPartial, isFalse);

    await store.submit('bed');
    await store.verify('bed');
    expect(store.progressFor(todayStamp())?.completed, 1);
    expect(store.progressFor(todayStamp())?.total, 1);
    expect(store.progressFor(todayStamp())?.isFull, isTrue);
    expect(store.progressFor(todayStamp())?.isPartial, isFalse);
  });

  List<HabitTask> recurringTasks() => const [
    HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
    HabitTask(
      id: 'homework',
      title: 'Домашнє завдання',
      points: 20,
      icon: 'homework',
      weekdays: [DateTime.saturday, DateTime.sunday],
    ),
    HabitTask(
      id: 'help',
      title: 'Допомогти',
      points: 8,
      icon: 'star',
      optional: true,
      weekdays: [DateTime.tuesday],
    ),
  ];

  test('recurring tasks only show on their days', () async {
    final monday = DateTime(2026, 8, 31);
    final store = testStore(now: () => monday, tasks: recurringTasks());
    await store.load();

    expect(store.dailyTasks.map((task) => task.id), ['bed', 'homework']);
    expect(store.todayDailyTasks.map((task) => task.id), ['bed']);
    expect(store.extraTasks, isEmpty);
    expect(store.pendingCount, 1);
    expect(store.todayPossiblePoints, 10);
    expect(store.todayEarnedPoints, 0);
    expect(store.progressFor('2026-08-31')?.total, 1);

    final tuesday = DateTime(2026, 9, 1);
    final tuesdayStore = testStore(now: () => tuesday, tasks: recurringTasks());
    await tuesdayStore.load();
    expect(tuesdayStore.todayDailyTasks.map((task) => task.id), ['bed']);
    expect(tuesdayStore.extraTasks.map((task) => task.id), ['help']);
    expect(tuesdayStore.extraPossiblePoints, 8);
    expect(tuesdayStore.todayPossiblePoints, 10);

    final saturday = DateTime(2026, 9, 5);
    final saturdayStore = testStore(
      now: () => saturday,
      tasks: recurringTasks(),
    );
    await saturdayStore.load();
    expect(saturdayStore.todayDailyTasks.map((task) => task.id), [
      'bed',
      'homework',
    ]);
    expect(saturdayStore.extraTasks, isEmpty);
    expect(saturdayStore.todayPossiblePoints, 30);
  });

  test('off-day tasks do not block the completion bonus', () async {
    final monday = DateTime(2026, 8, 31);
    final store = testStore(
      now: () => monday,
      tasks: const [
        HabitTask(id: 'teeth', title: 'Зуби', points: 10, icon: 'hygiene'),
        HabitTask(
          id: 'homework',
          title: 'Домашнє завдання',
          points: 20,
          icon: 'homework',
          weekdays: [DateTime.saturday, DateTime.sunday],
        ),
      ],
    );
    await store.load();

    await store.submit('teeth');
    expect(await store.verify('teeth'), 11);
    expect(store.totalPoints, 21);
    expect(store.progressFor('2026-08-31')?.isFull, isTrue);
  });

  test('completion bonus is awarded once per day', () async {
    final store = testStore(
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
      ],
    );
    await store.load();
    await store.submit('bed');
    expect(await store.verify('bed'), 11);
    expect(store.totalPoints, 21);

    final snapshot = store.exportBackup();

    await store.upsertTask(
      const HabitTask(
        id: 'dishes',
        title: 'Помити посуд',
        points: 5,
        icon: 'star',
        todayOnly: true,
      ),
    );
    await store.submit('dishes');
    expect(await store.verify('dishes'), 0);
    expect(store.totalPoints, 26);
    expect(store.progressFor(todayStamp())?.isFull, isTrue);

    final restored = BackupSnapshot.fromJson(
      jsonDecode(snapshot.encode()) as Map<String, dynamic>,
    );
    final target = testStore();
    await target.load();
    await target.importBackup(restored);
    expect(target.totalPoints, 21);
    await target.upsertTask(
      const HabitTask(
        id: 'dishes',
        title: 'Помити посуд',
        points: 5,
        icon: 'star',
        todayOnly: true,
      ),
    );
    await target.submit('dishes');
    expect(await target.verify('dishes'), 0);
    expect(target.totalPoints, 26);
  });

  test('day highlights survive history updates, reset, and backup', () async {
    final history = const DayHistory()
        .withHighlight('2026-08-26', '  Побачив веселку  ')
        .withDay(const DayProgress(day: '2026-08-26', completed: 1, total: 1))
        .withBonusDay('2026-08-26')
        .withLockedDay('2026-08-26')
        .withActivatedOn('2026-08-01');
    expect(history.highlightOn('2026-08-26'), 'Побачив веселку');
    expect(history.highlightOn('2026-08-27'), isNull);
    expect(history.withHighlight('2026-08-26', '   ').highlights, isEmpty);

    final decoded = DayHistory.fromJson(history.toJson());
    expect(decoded.highlightOn('2026-08-26'), 'Побачив веселку');
    expect(decoded.bonusOn('2026-08-26'), isTrue);
    expect(decoded.lockedOn('2026-08-26'), isTrue);
    expect(decoded.toJson()['highlights'], {'2026-08-26': 'Побачив веселку'});

    final old = DayHistory.fromJson({
      'activatedOn': '2026-08-01',
      'days': {
        '2026-08-01': {'completed': 1, 'total': 1},
      },
    });
    expect(old.highlights, isEmpty);
    expect(
      DayHistory.fromJson({
        'highlights': {'2026-08-02': '  ', '2026-08-03': 4},
      }).highlights,
      isEmpty,
    );

    final clock = DateTime(2026, 8, 27);
    final store = testStore(now: () => clock);
    await store.load();
    await store.saveDayHighlight('2026-08-27', '  Сьогодні було тихо  ');
    await store.saveDayHighlight('2026-08-26', 'Вчора була веселка');
    expect(store.highlightOn('2026-08-27'), 'Сьогодні було тихо');
    expect(store.highlightOn('2026-08-25'), isNull);

    final encoded = store.exportBackup().encode();
    final restored = BackupSnapshot.fromJson(
      jsonDecode(encoded) as Map<String, dynamic>,
    );
    expect(restored.history.highlightOn('2026-08-27'), 'Сьогодні було тихо');
    expect(restored.history.highlightOn('2026-08-26'), 'Вчора була веселка');

    final target = testStore(now: () => clock);
    await target.load();
    await target.importBackup(restored);
    expect(target.highlightOn('2026-08-27'), 'Сьогодні було тихо');
    expect(target.highlightOn('2026-08-26'), 'Вчора була веселка');

    await target.resetToday();
    expect(target.highlightOn('2026-08-27'), isNull);
    expect(target.highlightOn('2026-08-26'), 'Вчора була веселка');
  });

  test('streak counts consecutive full days and keeps today in progress', () {
    const history = DayHistory(
      days: {
        '2026-08-24': DayProgress(day: '2026-08-24', completed: 1, total: 1),
        '2026-08-25': DayProgress(day: '2026-08-25', completed: 1, total: 1),
        '2026-08-26': DayProgress(day: '2026-08-26', completed: 1, total: 1),
      },
    );
    expect(history.currentStreak('2026-08-26'), 3);
    expect(history.currentStreak('2026-08-27'), 3);
    expect(history.currentStreak('2026-08-28'), 0);
  });

  test('a missed day breaks the streak', () {
    const history = DayHistory(
      days: {
        '2026-08-24': DayProgress(day: '2026-08-24', completed: 1, total: 1),
        '2026-08-25': DayProgress(day: '2026-08-25', completed: 0, total: 1),
        '2026-08-26': DayProgress(day: '2026-08-26', completed: 1, total: 1),
      },
    );
    expect(history.currentStreak('2026-08-26'), 1);
  });

  test('streak walks across month boundaries', () {
    const history = DayHistory(
      days: {
        '2026-02-28': DayProgress(day: '2026-02-28', completed: 1, total: 1),
        '2026-03-01': DayProgress(day: '2026-03-01', completed: 1, total: 1),
      },
    );
    expect(history.currentStreak('2026-03-01'), 2);
  });

  test('verifying today grows the streak', () async {
    final clock = DateTime(2026, 8, 27);
    final store = testStore(
      now: () => clock,
      history: const DayHistory(
        activatedOn: '2026-08-25',
        days: {
          '2026-08-26': DayProgress(day: '2026-08-26', completed: 1, total: 1),
        },
      ),
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
      ],
    );
    await store.load();
    expect(store.streak, 1);

    await store.submit('bed');
    await store.verify('bed');
    expect(store.streak, 2);
  });

  test('skipped days keep yesterday and fill the gap as pending', () async {
    final memory = <String, String>{};
    memory[LocalTaskRepository.legacyKey] = jsonEncode(
      TaskSnapshot(
        day: '2026-08-26',
        tasks: const [
          HabitTask(
            id: 'bed',
            title: 'Застелити ліжко',
            points: 10,
            icon: 'bed',
            status: TaskStatus.verified,
          ),
          HabitTask(
            id: 'help',
            title: 'Допомогти',
            points: 8,
            icon: 'star',
            optional: true,
            status: TaskStatus.verified,
          ),
        ],
      ).toJson(),
    );

    final repo = LocalTaskRepository(
      (key) async => memory[key],
      (key, value) async => memory[key] = value,
      now: () => DateTime(2026, 8, 28),
    );
    final loaded = await repo.loadToday();

    expect(loaded.current.day, '2026-08-28');
    expect(loaded.days.keys.toList()..sort(), [
      '2026-08-26',
      '2026-08-27',
      '2026-08-28',
    ]);
    expect(
      loaded.days['2026-08-26']!.tasks
          .singleWhere((t) => t.id == 'bed')
          .isVerified,
      isTrue,
    );
    expect(loaded.days['2026-08-27']!.tasks.map((task) => task.id), [
      'bed',
      'help',
    ]);
    expect(
      loaded.days['2026-08-27']!.tasks.every((task) => task.isPending),
      isTrue,
    );
    expect(loaded.current.tasks.every((task) => task.isPending), isTrue);
  });

  test('can complete a task from yesterday', () async {
    final clock = DateTime(2026, 8, 27);
    final store = HabitStore(
      pointsRepo: InMemoryPointsRepository(),
      taskRepo: InMemoryTaskRepository(
        const TaskSnapshot(
          day: '2026-08-27',
          tasks: [
            HabitTask(
              id: 'bed',
              title: 'Застелити ліжко',
              points: 10,
              icon: 'bed',
            ),
          ],
        ),
        days: {
          '2026-08-26': const TaskSnapshot(
            day: '2026-08-26',
            tasks: [
              HabitTask(
                id: 'bed',
                title: 'Застелити ліжко',
                points: 10,
                icon: 'bed',
              ),
              HabitTask(
                id: 'help',
                title: 'Допомогти',
                points: 8,
                icon: 'star',
                optional: true,
              ),
            ],
          ),
        },
      ),
      parentAuth: InMemoryParentAuth('mama'),
      gamePlays: InMemoryGamePlaysRepository(),
      goalRepo: InMemoryGoalRepository(),
      historyRepo: InMemoryDayHistoryRepository(
        const DayHistory(activatedOn: '2026-08-26'),
      ),
      celebrateFor: Duration.zero,
      now: () => clock,
    );
    await store.load();

    expect(store.canCompleteDay('2026-08-26'), isTrue);
    expect(store.tasksOn('2026-08-26'), hasLength(2));
    await store.submit('bed', day: '2026-08-26');
    await store.verify('bed', day: '2026-08-26');

    expect(store.totalPoints, 21);
    expect(store.pendingHighlightDay, '2026-08-26');
    expect(store.tasksOn('2026-08-26').first.isVerified, isTrue);
    expect(store.tasks.single.isPending, isTrue);
    expect(store.progressFor('2026-08-26')?.completed, 1);
    expect(store.progressFor('2026-08-26')?.total, 1);
    expect(store.celebrating, isFalse);
  });

  test('a past day only shows tasks scheduled that day', () async {
    final clock = DateTime(2026, 9, 1);
    final store = HabitStore(
      pointsRepo: InMemoryPointsRepository(),
      taskRepo: InMemoryTaskRepository(
        const TaskSnapshot(
          day: '2026-09-01',
          tasks: [
            HabitTask(
              id: 'bed',
              title: 'Застелити ліжко',
              points: 10,
              icon: 'bed',
            ),
          ],
        ),
        days: {
          '2026-08-31': const TaskSnapshot(
            day: '2026-08-31',
            tasks: [
              HabitTask(
                id: 'bed',
                title: 'Застелити ліжко',
                points: 10,
                icon: 'bed',
              ),
              HabitTask(
                id: 'homework',
                title: 'Домашнє завдання',
                points: 20,
                icon: 'homework',
                weekdays: [DateTime.saturday, DateTime.sunday],
              ),
            ],
          ),
        },
      ),
      parentAuth: InMemoryParentAuth('mama'),
      gamePlays: InMemoryGamePlaysRepository(),
      goalRepo: InMemoryGoalRepository(),
      historyRepo: InMemoryDayHistoryRepository(),
      celebrateFor: Duration.zero,
      now: () => clock,
    );
    await store.load();

    expect(store.tasksOn('2026-08-31').map((task) => task.id), ['bed']);
    expect(store.progressFor('2026-08-31')?.total, 1);
    expect(store.progressFor('2026-08-31')?.completed, 0);
  });

  test('three strikes apply the penalty and stay until the next day', () async {
    var clock = DateTime(2026, 8, 29);
    final store = testStore(points: 25, now: () => clock);
    await store.load();

    var result = await store.addStrike();
    expect(result.penaltyHit, isFalse);
    expect(store.strikes, 1);
    expect(store.totalPoints, 25);
    expect(store.canStrike, isTrue);

    result = await store.addStrike();
    expect(result.penaltyHit, isFalse);
    expect(store.strikes, 2);
    expect(store.canStrike, isTrue);

    result = await store.addStrike();
    expect(result.penaltyHit, isTrue);
    expect(result.applied, -10);
    expect(store.strikes, 3);
    expect(store.canStrike, isFalse);
    expect(store.totalPoints, 15);

    result = await store.addStrike();
    expect(result.penaltyHit, isFalse);
    expect(store.strikes, 3);
    expect(store.totalPoints, 15);

    clock = DateTime(2026, 9, 1);
    await store.load();
    expect(store.strikes, 0);
    expect(store.canStrike, isTrue);
    expect(store.totalPoints, 15);
  });

  test('strikes from yesterday reset when the day changes', () async {
    var clock = DateTime(2026, 8, 29);
    final store = testStore(points: 25, now: () => clock);
    await store.load();

    await store.addStrike();
    await store.addStrike();
    expect(store.strikes, 2);

    clock = DateTime(2026, 8, 30);
    await store.ensureToday();
    expect(store.strikes, 0);
    expect(store.canStrike, isTrue);
    expect(store.totalPoints, 25);
  });

  test(
    'strike penalty uses the parent amount and never goes below zero',
    () async {
      var clock = DateTime(2026, 8, 29);
      final store = testStore(points: 4, penaltyPoints: 20, now: () => clock);
      await store.load();
      expect(store.penaltyPoints, 20);

      await store.addStrike();
      await store.addStrike();
      final result = await store.addStrike();
      expect(result.penaltyHit, isTrue);
      expect(result.applied, -4);
      expect(store.totalPoints, 0);
      expect(store.strikes, 3);
    },
  );

  test('parent can change penalty points and clear strikes', () async {
    final store = testStore(points: 30, strikes: 2);
    await store.load();

    await store.setPenaltyPoints(7);
    expect(store.penaltyPoints, 7);
    await store.setPenaltyPoints(0);
    expect(store.penaltyPoints, 7);

    await store.clearStrikes();
    expect(store.strikes, 0);
  });

  test('backup round-trips strikes and penalty points', () async {
    final source = testStore(points: 40, strikes: 2, penaltyPoints: 15);
    await source.load();
    final snapshot = source.exportBackup();
    expect(snapshot.strikes, 2);
    expect(snapshot.penaltyPoints, 15);

    final encoded = snapshot.encode();
    final restored = BackupSnapshot.fromJson(
      jsonDecode(encoded) as Map<String, dynamic>,
    );
    expect(restored.strikes, 2);
    expect(restored.penaltyPoints, 15);

    final old = BackupSnapshot.fromJson({
      'app': 'axo',
      'format': 1,
      'exportedAt': '2026-08-29T00:00:00.000Z',
      'data': {
        'points': 10,
        'onboardingComplete': true,
        'tasks': TaskSnapshot(day: todayStamp(), tasks: const []).toJson(),
        'goals': <dynamic>[],
        'history': const DayHistory().toJson(),
        'gamePlays': GamePlaysSnapshot.empty().toJson(),
      },
    });
    expect(old.strikes, 0);
    expect(old.penaltyPoints, AppConfig.defaultPenaltyPoints);

    final target = testStore(points: 1, strikes: 0, penaltyPoints: 10);
    await target.load();
    await target.importBackup(snapshot);
    expect(target.strikes, 2);
    expect(target.penaltyPoints, 15);
  });

  test('parents can add or take points, never below zero', () async {
    final store = testStore(points: 20);
    await store.load();

    expect(await store.adjustPoints(15), 15);
    expect(store.totalPoints, 35);
    expect(await store.adjustPoints(-40), -35);
    expect(store.totalPoints, 0);
    expect(await store.adjustPoints(-5), 0);
    expect(store.totalPoints, 0);
    expect(await store.adjustPoints(0), 0);
  });

  test('password can be replaced without the current one', () async {
    final store = testStore();
    await store.load();
    await store.setParentPassword('abcd');
    expect(store.checkPassword('4826'), isFalse);
    expect(store.checkPassword('abcd'), isTrue);
  });

  test('password can be skipped and turned off', () async {
    final store = testStore(password: null);
    await store.load();
    expect(store.hasParentPassword, isFalse);
    expect(store.checkPassword(''), isFalse);
    await store.setParentPassword('mama');
    expect(store.hasParentPassword, isTrue);
    expect(store.checkPassword('mama'), isTrue);

    await store.setParentPassword('');
    expect(store.hasParentPassword, isFalse);
    expect(store.checkPassword('mama'), isFalse);
    expect(store.checkPassword(''), isFalse);
  });

  test('onboarding without a password still activates the family', () async {
    final flags = InMemoryOnboardingFlags();
    final auth = InMemoryParentAuth();
    final store = HabitStore(
      pointsRepo: InMemoryPointsRepository(),
      taskRepo: InMemoryTaskRepository(
        TaskSnapshot(day: todayStamp(), tasks: const []),
      ),
      parentAuth: auth,
      gamePlays: InMemoryGamePlaysRepository(),
      goalRepo: InMemoryGoalRepository(),
      historyRepo: InMemoryDayHistoryRepository(),
      onboardingFlags: flags,
      celebrateFor: Duration.zero,
    );
    await store.load();
    await store.completeOnboarding(password: '', startingPoints: 20);
    expect(store.needsOnboarding, isFalse);
    expect(store.hasParentPassword, isFalse);
    expect(store.parentPassword, '');
    expect(store.totalPoints, 20);
    expect(store.history.activatedOn, todayStamp());
  });

  test('a game round is ten items then complete', () {
    final round = GameRound();
    for (var i = 0; i < 7; i++) {
      round.record(true);
    }
    for (var i = 0; i < 3; i++) {
      round.record(false);
    }
    expect(round.correct, 7);
    expect(round.wrong, 3);
    expect(round.answered, AppConfig.roundLength);
    expect(round.isComplete, isTrue);
    round.reset();
    expect(round.answered, 0);
    expect(round.isComplete, isFalse);
  });

  test('games award points until the play limit', () async {
    final store = testStore();
    await store.load();

    for (var i = 0; i < AppConfig.rewardedPlays; i++) {
      expect(await store.tryAwardGamePlay('english'), 5);
    }
    expect(await store.tryAwardGamePlay('english'), 0);
    expect(store.totalPoints, AppConfig.rewardedPlays * 5);
    expect(store.playsUsed('english'), AppConfig.rewardedPlays);
    expect(store.playsLeft('english'), 0);
    expect(store.gamesLocked, isTrue);
    expect(await store.tryAwardGamePlay('spelling'), 0);
  });

  test('game rounds unlock again after the rest window', () async {
    var clock = DateTime(2026, 9, 1, 12);
    final store = testStore(now: () => clock);
    await store.load();

    expect(await store.tryAwardGamePlay('english'), 5);
    expect(await store.tryAwardGamePlay('spelling'), 5);
    expect(await store.tryAwardGamePlay('memory'), 5);
    expect(await store.tryAwardGamePlay('division'), 5);
    expect(await store.tryAwardGamePlay('simon'), 5);
    expect(store.windowLeft, 0);
    expect(store.gamesLocked, isTrue);

    clock = clock.add(const Duration(minutes: 14));
    expect(store.windowLeft, 0);

    clock = clock.add(const Duration(minutes: 1));
    expect(store.windowLeft, AppConfig.rewardedPlays);
    expect(store.gamesLocked, isFalse);
    expect(await store.tryAwardGamePlay('english'), 5);
  });

  test('cooldown only starts if the rounds fall in the rest window', () async {
    var clock = DateTime(2026, 9, 1, 12);
    final store = testStore(now: () => clock);
    await store.load();

    expect(await store.tryAwardGamePlay('english'), 5);
    expect(store.gamesLocked, isFalse);

    clock = clock.add(AppConfig.playLimitWindow);
    expect(await store.tryAwardGamePlay('spelling'), 5);
    expect(await store.tryAwardGamePlay('memory'), 5);
    expect(store.gamesLocked, isFalse);
    expect(store.windowUsed, 2);
  });

  test('a full rest window starts after clustered rounds', () async {
    var clock = DateTime(2026, 9, 1, 12);
    final store = testStore(now: () => clock);
    await store.load();

    expect(await store.tryAwardGamePlay('english'), 5);
    clock = clock.add(const Duration(minutes: 3));
    expect(await store.tryAwardGamePlay('spelling'), 5);
    clock = clock.add(const Duration(minutes: 3));
    expect(await store.tryAwardGamePlay('memory'), 5);
    clock = clock.add(const Duration(minutes: 3));
    expect(await store.tryAwardGamePlay('division'), 5);
    clock = clock.add(const Duration(minutes: 3));
    expect(await store.tryAwardGamePlay('simon'), 5);
    expect(store.gamesLocked, isTrue);
    expect(store.playsCooldown, AppConfig.playLimitWindow);

    clock = clock.add(const Duration(minutes: 14));
    expect(store.gamesLocked, isTrue);

    clock = clock.add(const Duration(minutes: 1));
    expect(store.gamesLocked, isFalse);
  });

  test('per-game point caps stay after the cooldown', () async {
    var clock = DateTime(2026, 9, 1, 12);
    final store = testStore(now: () => clock);
    await store.load();

    for (var i = 0; i < AppConfig.rewardedPlays; i++) {
      expect(await store.tryAwardGamePlay('english'), 5);
    }
    expect(store.playsUsed('english'), AppConfig.rewardedPlays);
    expect(store.playsUsed('spelling'), 0);
    expect(store.gamesLocked, isTrue);

    clock = clock.add(AppConfig.playLimitWindow);
    expect(store.gamesLocked, isFalse);
    expect(store.playsUsed('english'), AppConfig.rewardedPlays);
    expect(await store.tryAwardGamePlay('english'), 0);
    expect(await store.tryAwardGamePlay('spelling'), 5);
    expect(store.playsUsed('spelling'), 1);
    expect(store.playsUsed('english'), AppConfig.rewardedPlays);
  });

  test('parent can change play rounds and rest time', () async {
    var clock = DateTime(2026, 9, 1, 12);
    final store = testStore(now: () => clock);
    await store.load();
    expect(store.rewardedPlays, 5);
    expect(store.playLimitMinutes, 15);

    await store.setGameLimit(rounds: 3, restMinutes: 30);
    expect(store.rewardedPlays, 3);
    expect(store.playLimitMinutes, 30);
    expect(store.playLimitWindow, const Duration(minutes: 30));

    await store.setGameLimit(rounds: 0, restMinutes: 1);
    expect(store.rewardedPlays, 3);
    expect(store.playLimitMinutes, 30);
    expect(store.gameLimitEnabled, isTrue);

    expect(await store.tryAwardGamePlay('english'), 5);
    expect(await store.tryAwardGamePlay('spelling'), 5);
    expect(await store.tryAwardGamePlay('memory'), 5);
    expect(store.gamesLocked, isTrue);
    expect(store.playsCooldown, const Duration(minutes: 30));
  });

  test('parent can turn off game limits', () async {
    final store = testStore();
    await store.load();
    expect(store.gameLimitEnabled, isTrue);

    await store.setGameLimit(enabled: false);
    expect(store.gameLimitEnabled, isFalse);
    expect(store.gamesLocked, isFalse);

    for (var i = 0; i < AppConfig.rewardedPlays + 3; i++) {
      expect(await store.tryAwardGamePlay('english'), 5);
    }
    expect(store.totalPoints, (AppConfig.rewardedPlays + 3) * 5);
    expect(store.playsLeft('english'), AppConfig.rewardedPlays);
    expect(store.gamesLocked, isFalse);
    expect(await store.tryAwardGamePlay('spelling'), 5);
  });

  test('backup round-trips game limit settings', () async {
    final source = testStore(
      gameLimitEnabled: false,
      rewardedPlays: 3,
      playLimitMinutes: 30,
    );
    await source.load();
    final snapshot = source.exportBackup();
    expect(snapshot.gameLimitEnabled, isFalse);
    expect(snapshot.rewardedPlays, 3);
    expect(snapshot.playLimitMinutes, 30);

    final encoded = snapshot.encode();
    final restored = BackupSnapshot.fromJson(
      jsonDecode(encoded) as Map<String, dynamic>,
    );
    expect(restored.gameLimitEnabled, isFalse);
    expect(restored.rewardedPlays, 3);
    expect(restored.playLimitMinutes, 30);

    final old = BackupSnapshot.fromJson({
      'app': 'axo',
      'format': 1,
      'exportedAt': '2026-08-29T00:00:00.000Z',
      'data': {
        'points': 10,
        'onboardingComplete': true,
        'tasks': TaskSnapshot(day: todayStamp(), tasks: const []).toJson(),
        'goals': <dynamic>[],
        'history': const DayHistory().toJson(),
        'gamePlays': GamePlaysSnapshot.empty().toJson(),
      },
    });
    expect(old.gameLimitEnabled, AppConfig.defaultGameLimitEnabled);
    expect(old.rewardedPlays, AppConfig.rewardedPlays);
    expect(old.playLimitMinutes, AppConfig.playLimitMinutes);

    final target = testStore(rewardedPlays: 8, playLimitMinutes: 45);
    await target.load();
    await target.importBackup(snapshot);
    expect(target.gameLimitEnabled, isFalse);
    expect(target.rewardedPlays, 3);
    expect(target.playLimitMinutes, 30);
  });

  test('backup round-trips completion bonus settings', () async {
    final source = testStore(
      completionBonusEnabled: false,
      completionBonusPoints: 15,
      streakBonusEnabled: false,
      streakBonusMaxPoints: 8,
    );
    await source.load();
    final snapshot = source.exportBackup();
    expect(snapshot.completionBonusEnabled, isFalse);
    expect(snapshot.completionBonusPoints, 15);
    expect(snapshot.streakBonusEnabled, isFalse);
    expect(snapshot.streakBonusMaxPoints, 8);

    final encoded = snapshot.encode();
    final restored = BackupSnapshot.fromJson(
      jsonDecode(encoded) as Map<String, dynamic>,
    );
    expect(restored.completionBonusEnabled, isFalse);
    expect(restored.completionBonusPoints, 15);
    expect(restored.streakBonusEnabled, isFalse);
    expect(restored.streakBonusMaxPoints, 8);

    final old = BackupSnapshot.fromJson({
      'app': 'axo',
      'format': 1,
      'exportedAt': '2026-08-29T00:00:00.000Z',
      'data': {
        'points': 10,
        'onboardingComplete': true,
        'tasks': TaskSnapshot(day: todayStamp(), tasks: const []).toJson(),
        'goals': <dynamic>[],
        'history': const DayHistory().toJson(),
        'gamePlays': GamePlaysSnapshot.empty().toJson(),
      },
    });
    expect(old.completionBonusEnabled, AppConfig.defaultCompletionBonusEnabled);
    expect(old.completionBonusPoints, AppConfig.defaultCompletionBonusPoints);
    expect(old.streakBonusEnabled, AppConfig.defaultStreakBonusEnabled);
    expect(old.streakBonusMaxPoints, AppConfig.defaultStreakBonusMaxPoints);

    final target = testStore(
      completionBonusEnabled: true,
      completionBonusPoints: 40,
      streakBonusEnabled: true,
      streakBonusMaxPoints: 20,
    );
    await target.load();
    await target.importBackup(snapshot);
    expect(target.completionBonusEnabled, isFalse);
    expect(target.completionBonusPoints, 15);
    expect(target.streakBonusEnabled, isFalse);
    expect(target.streakBonusMaxPoints, 8);
  });

  test(
    'backup round-trips language and old files keep the current one',
    () async {
      final source = testStore(language: AppLanguage.en);
      await source.load();
      final snapshot = source.exportBackup();
      expect(snapshot.language, 'en');
      expect(snapshot.encode().contains('"language": "en"'), isTrue);

      final target = testStore(language: AppLanguage.uk);
      await target.load();
      await target.importBackup(snapshot);
      expect(target.language, AppLanguage.en);
      expect(S.hello, 'Hi!');

      final old = BackupSnapshot.fromJson({
        'app': 'axo',
        'format': 2,
        'exportedAt': '2026-08-29T00:00:00.000Z',
        'data': {
          'points': 3,
          'onboardingComplete': true,
          'tasks': TaskSnapshot(day: todayStamp(), tasks: const []).toJson(),
          'goals': <dynamic>[],
          'history': const DayHistory().toJson(),
          'gamePlays': GamePlaysSnapshot.empty().toJson(),
        },
      });
      expect(old.language, isNull);
      await target.importBackup(old);
      expect(target.language, AppLanguage.en);
      S.language = AppLanguage.uk;
    },
  );

  test('backup round-trips the day highlight setting', () async {
    final source = testStore(dayHighlightEnabled: false);
    await source.load();
    final snapshot = source.exportBackup();
    expect(snapshot.dayHighlightEnabled, isFalse);

    final restored = BackupSnapshot.fromJson(
      jsonDecode(snapshot.encode()) as Map<String, dynamic>,
    );
    expect(restored.dayHighlightEnabled, isFalse);

    final old = BackupSnapshot.fromJson({
      'app': 'axo',
      'format': 1,
      'exportedAt': '2026-08-29T00:00:00.000Z',
      'data': {
        'points': 10,
        'onboardingComplete': true,
        'tasks': TaskSnapshot(day: todayStamp(), tasks: const []).toJson(),
        'goals': <dynamic>[],
        'history': const DayHistory().toJson(),
        'gamePlays': GamePlaysSnapshot.empty().toJson(),
      },
    });
    expect(old.dayHighlightEnabled, AppConfig.defaultDayHighlightEnabled);

    final target = testStore();
    await target.load();
    await target.importBackup(snapshot);
    expect(target.dayHighlightEnabled, isFalse);
  });

  test('old daily play counts start a fresh window', () {
    final snapshot = GamePlaysSnapshot.fromJson({
      'day': '2026-08-29',
      'counts': {'english': 3},
    });
    expect(snapshot.rounds, isEmpty);
  });

  test('game rounds award different points by mode', () async {
    final store = testStore();
    await store.load();

    expect(await store.tryAwardGamePlay('times_tables', points: 1), 1);
    expect(store.totalPoints, 1);
    expect(await store.tryAwardGamePlay('times_tables', points: 3), 3);
    expect(await store.tryAwardGamePlay('times_tables', points: 5), 5);
    expect(await store.tryAwardGamePlay('times_tables', points: 5), 5);
    expect(await store.tryAwardGamePlay('times_tables', points: 5), 5);
    expect(await store.tryAwardGamePlay('times_tables', points: 5), 0);
    expect(store.totalPoints, 19);
  });

  testWidgets('game banner counts scored rounds as used out of the limit', (
    tester,
  ) async {
    var clock = DateTime(2026, 9, 1, 12);
    final store = testStore(now: () => clock);
    await store.load();

    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: const MaterialApp(
          home: Scaffold(body: GamePlaysBanner(gameId: 'english')),
        ),
      ),
    );
    await tester.pump();
    expect(find.text(S.gamePointsLeft), findsOneWidget);
    expect(find.text('0/${AppConfig.rewardedPlays}'), findsOneWidget);

    expect(await store.tryAwardGamePlay('spelling'), 5);
    await tester.pump();
    expect(find.text('0/${AppConfig.rewardedPlays}'), findsOneWidget);

    expect(await store.tryAwardGamePlay('english'), 5);
    await tester.pump();
    expect(find.text('1/${AppConfig.rewardedPlays}'), findsOneWidget);
  });

  testWidgets('game setup shows point rounds then training after the cap', (
    tester,
  ) async {
    var clock = DateTime(2026, 9, 1, 12);
    final store = testStore(now: () => clock);
    await store.load();

    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: GameSetupBody(gameId: 'english', onStart: () {}),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('0/${AppConfig.rewardedPlays}'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );

    for (var i = 0; i < AppConfig.rewardedPlays; i++) {
      expect(await store.tryAwardGamePlay('english'), 5);
    }
    await tester.pump();
    expect(
      find.text(S.gamePointsGone(AppConfig.rewardedPlays)),
      findsOneWidget,
    );
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );

    clock = clock.add(AppConfig.playLimitWindow);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(S.practiceMode), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
  });

  testWidgets('game setup stays open when the parent turns limits off', (
    tester,
  ) async {
    final store = testStore(gameLimitEnabled: false);
    await store.load();

    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: GameSetupBody(gameId: 'english', onStart: () {}),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('0/${AppConfig.rewardedPlays}'), findsNothing);
    expect(find.text(S.practiceMode), findsNothing);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );

    for (var i = 0; i < AppConfig.rewardedPlays; i++) {
      expect(await store.tryAwardGamePlay('english'), 5);
    }
    await tester.pump();
    expect(store.gamesLocked, isFalse);
    expect(find.text(S.gamePointsGone(AppConfig.rewardedPlays)), findsNothing);
    expect(find.text(S.practiceMode), findsNothing);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
  });

  testWidgets('game cards keep showing point progress when limits are off', (
    tester,
  ) async {
    final store = testStore(gameLimitEnabled: false);
    await store.load();

    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(body: GameCardsRow(games: miniGames.take(1).toList())),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('0/${AppConfig.rewardedPlays}'), findsOneWidget);

    await store.tryAwardGamePlay(miniGames.first.id);
    await tester.pump();
    expect(find.text('1/${AppConfig.rewardedPlays}'), findsOneWidget);
  });

  test('home recents fill from the catalog then last played', () {
    expect(pickRecentMiniGames(const []).map((game) => game.id), [
      AppConfig.timesTablesGame,
      AppConfig.spellingGame,
    ]);
    expect(
      pickRecentMiniGames(const [AppConfig.englishGame]).map((game) => game.id),
      [AppConfig.englishGame, AppConfig.timesTablesGame],
    );
    expect(
      pickRecentMiniGames(const [AppConfig.englishGame, AppConfig.spellingGame])
          .map((game) => game.id),
      [AppConfig.englishGame, AppConfig.spellingGame],
    );
  });

  test('last played games stay first after a reload', () async {
    final recents = InMemoryGameRecentsRepository();
    final store = testStore(gameRecents: recents);
    await store.load();
    await store.markGamePlayed(AppConfig.englishGame);
    await store.markGamePlayed(AppConfig.spellingGame);
    expect(store.recentGameIds, [
      AppConfig.spellingGame,
      AppConfig.englishGame,
    ]);

    final reopened = testStore(gameRecents: recents);
    await reopened.load();
    expect(reopened.recentGameIds, [
      AppConfig.spellingGame,
      AppConfig.englishGame,
    ]);
  });

  testWidgets('home shows two games and opens the full list', (tester) async {
    final store = testStore();
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.byKey(const Key('all-games')),
      300,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.text(S.timesTables), findsOneWidget);
    expect(find.text(S.spelling), findsOneWidget);
    expect(find.text(S.english), findsNothing);

    await tester.tap(find.byKey(const Key('all-games')));
    await tester.pumpAndSettle();

    expect(find.byType(GamesScreen), findsOneWidget);
    expect(find.text(S.english), findsOneWidget);
    expect(find.text(S.division), findsOneWidget);
    expect(find.text(S.memory), findsOneWidget);
    expect(find.text(S.simon), findsOneWidget);
  });

  testWidgets('a recently played game replaces a card on home', (tester) async {
    final store = testStore();
    await store.load();
    await store.markGamePlayed(AppConfig.englishGame);
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.byKey(const Key('all-games')),
      300,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.text(S.english), findsOneWidget);
    expect(find.text(S.timesTables), findsOneWidget);
    expect(find.text(S.spelling), findsNothing);
  });

  test('a math round does not repeat a problem', () {
    final times = ShuffledDeck(
      items: TimesTablesProblem.all(1, 5),
      random: Random(1),
    );
    final timesRound = [for (var i = 0; i < 10; i++) times.next()];
    expect(timesRound.toSet(), hasLength(10));

    final divisions = ShuffledDeck(
      items: DivisionProblem.all(1, 5),
      random: Random(2),
    );
    final divisionRound = [for (var i = 0; i < 10; i++) divisions.next()];
    expect(divisionRound.toSet(), hasLength(10));
  });

  test('math decks reshuffle without repeating the last problem', () {
    final all = TimesTablesProblem.all(6, 10);
    expect(all, hasLength(25));
    final deck = ShuffledDeck(items: all, random: Random(3));
    final first = [for (var i = 0; i < all.length; i++) deck.next()];
    expect(first.toSet(), hasLength(all.length));
    expect(deck.next(), isNot(first.last));
  });

  test('division problems always divide evenly', () {
    final random = Random(1);
    for (var i = 0; i < 200; i++) {
      final problem = DivisionProblem.generate(random, 1, 10);
      expect(problem.divisor, greaterThan(0));
      expect(problem.dividend, problem.divisor * problem.answer);
      expect(problem.answer, inInclusiveRange(1, 10));
    }
  });

  test('memory deck deals matching pairs', () {
    final tiles = MemoryDeck.deal(Random(2), pairs: AppConfig.memoryPairs);
    expect(tiles, hasLength(16));
    final counts = <int, int>{};
    for (final tile in tiles) {
      counts[tile.faceIndex] = (counts[tile.faceIndex] ?? 0) + 1;
    }
    expect(counts.length, 8);
    expect(counts.values.every((n) => n == 2), isTrue);
  });

  testWidgets('home keeps the last two played games', (tester) async {
    final store = testStore();
    await store.load();
    await store.markGamePlayed(AppConfig.divisionGame);
    await store.markGamePlayed(AppConfig.memoryGame);
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.byKey(const Key('all-games')),
      300,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.text(S.memory), findsOneWidget);
    expect(find.text(S.division), findsOneWidget);
    expect(find.text(S.timesTables), findsNothing);
    expect(find.text(S.spelling), findsNothing);
  });

  testWidgets('division round shows an even problem', (tester) async {
    final store = testStore();
    await store.load();
    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.cute,
          home: DivisionScreen(random: Random(1)),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text(S.letsGo));
    await tester.pump();

    expect(find.textContaining('÷'), findsOneWidget);
  });

  testWidgets('memory match stays open and mismatch flips back', (
    tester,
  ) async {
    final store = testStore();
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.cute,
          home: MemoryScreen(
            pairs: 2,
            mismatchHold: Duration.zero,
            tiles: [
              MemoryTile(id: 0, faceIndex: 0),
              MemoryTile(id: 1, faceIndex: 1),
              MemoryTile(id: 2, faceIndex: 0),
              MemoryTile(id: 3, faceIndex: 1),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text(S.letsGo));
    await tester.pump();

    Finder boardIcon(IconData icon) => find.descendant(
      of: find.byKey(const Key('memory-board')),
      matching: find.byIcon(icon),
    );

    expect(boardIcon(Icons.pets_rounded), findsNothing);

    await tester.tap(find.byKey(const Key('memory-0')));
    await tester.pump();
    expect(boardIcon(Icons.pets_rounded), findsOneWidget);

    await tester.tap(find.byKey(const Key('memory-1')));
    await tester.pumpAndSettle();
    expect(boardIcon(Icons.pets_rounded), findsNothing);
    expect(boardIcon(Icons.star_rounded), findsNothing);

    await tester.tap(find.byKey(const Key('memory-0')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('memory-2')));
    await tester.pump();
    expect(boardIcon(Icons.pets_rounded), findsNWidgets(2));

    await tester.tap(find.byKey(const Key('memory-1')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('memory-3')));
    await tester.pump();
    await tester.pump();

    expect(store.playsUsed(AppConfig.memoryGame), 1);
    expect(store.totalPoints, AppConfig.memoryRoundPoints);
    expect(find.text(S.correct), findsOneWidget);
    expect(find.text(S.wrongCount), findsNothing);
  });

  test('simon sequence stays in range and grows by one', () {
    final random = Random(1);
    final first = SimonSequence.ofLength(2, random, pads: 4);
    expect(first, hasLength(2));
    expect(first.every((i) => i >= 0 && i < 4), isTrue);
    final grown = SimonSequence.grow(first, random, pads: 4);
    expect(grown, hasLength(3));
    expect(grown.sublist(0, 2), first);
    expect(grown.last, inInclusiveRange(0, 3));
  });

  testWidgets('simon repeats the sequence and awards a round', (tester) async {
    final store = testStore();
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.cute,
          home: SimonScreen(
            startLength: 1,
            turns: 1,
            sequence: const [0],
            stepHold: Duration.zero,
            gapHold: Duration.zero,
            missHold: Duration.zero,
            tapHold: Duration.zero,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text(S.letsGo));
    await tester.pump();

    expect(find.byKey(const Key('simon-0')), findsOneWidget);
    await tester.tap(find.byKey(const Key('simon-0')));
    await tester.pump();

    expect(store.playsUsed(AppConfig.simonGame), 1);
    expect(store.totalPoints, AppConfig.simonRoundPoints);
    expect(find.text(S.roundDone), findsOneWidget);
    expect(find.text(S.correctCount), findsOneWidget);
  });

  testWidgets('simon counts a miss and still finishes the round', (
    tester,
  ) async {
    final store = testStore();
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.cute,
          home: SimonScreen(
            startLength: 1,
            turns: 1,
            sequence: const [0],
            stepHold: Duration.zero,
            gapHold: Duration.zero,
            missHold: Duration.zero,
            tapHold: Duration.zero,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text(S.letsGo));
    await tester.pump();

    await tester.tap(find.byKey(const Key('simon-1')));
    await tester.pump();

    expect(store.playsUsed(AppConfig.simonGame), 1);
    expect(store.totalPoints, AppConfig.simonRoundPoints);
    expect(find.text(S.roundDone), findsOneWidget);
    expect(find.text('0'), findsWidgets);
    expect(find.text('1'), findsWidgets);
  });

  testWidgets('simon cheers before the next sequence', (tester) async {
    final store = testStore();
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.cute,
          home: SimonScreen(
            startLength: 1,
            turns: 2,
            sequence: const [0],
            stepHold: Duration.zero,
            gapHold: Duration.zero,
            missHold: Duration.zero,
            tapHold: Duration.zero,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text(S.letsGo));
    await tester.pump();
    await tester.tap(find.byKey(const Key('simon-0')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(S.correct), findsOneWidget);
    expect(find.text(S.roundDone), findsNothing);

    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump();
  });

  testWidgets('simon keeps going after a miss before the next sequence', (
    tester,
  ) async {
    final store = testStore();
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.cute,
          home: SimonScreen(
            startLength: 1,
            turns: 2,
            sequence: const [0],
            stepHold: Duration.zero,
            gapHold: Duration.zero,
            missHold: Duration.zero,
            tapHold: Duration.zero,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text(S.letsGo));
    await tester.pump();
    await tester.tap(find.byKey(const Key('simon-1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(S.keepGoing), findsOneWidget);
    expect(find.text(S.roundDone), findsNothing);

    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump();
  });

  testWidgets('simon fills a pad only briefly after a tap', (tester) async {
    final store = testStore();
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Color padColor() {
      final container = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byKey(const Key('simon-0')),
          matching: find.byType(AnimatedContainer),
        ),
      );
      return (container.decoration! as BoxDecoration).color!;
    }

    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.cute,
          home: SimonScreen(
            startLength: 2,
            turns: 1,
            sequence: const [0, 0],
            stepHold: Duration.zero,
            gapHold: Duration.zero,
            missHold: Duration.zero,
            tapHold: const Duration(milliseconds: 200),
            flashHold: Duration.zero,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text(S.letsGo));
    await tester.pump();

    expect(padColor(), Colors.white);

    await tester.tap(find.byKey(const Key('simon-0')));
    await tester.pump();
    expect(padColor(), AppColors.pinkDark);

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(padColor(), Colors.white);

    await tester.tap(find.byKey(const Key('simon-0')));
    await tester.pump();
    expect(padColor(), AppColors.pinkDark);

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.text(S.roundDone), findsOneWidget);
  });

  testWidgets('parent settings lists daily tasks', (tester) async {
    final store = testStore(
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
      ],
    );
    await store.load();

    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.cute,
          home: const ParentSettingsScreen(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Щоденні завдання'), findsOneWidget);
    expect(find.text(S.dailyTasksHint), findsOneWidget);
    expect(find.text('Застелити ліжко'), findsNothing);
    expect(find.text('Щоденні додаткові завдання'), findsOneWidget);
    expect(find.text(S.dailyOptionalTasksHint), findsOneWidget);
    expect(find.text('Цілі'), findsOneWidget);
    expect(find.text(S.goalsHint), findsOneWidget);
    expect(find.text('Бонус і штраф'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Резервна копія'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Резервна копія'), findsOneWidget);
    expect(find.text('Експорт і імпорт'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text(S.resetToday),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Батьківський пароль'), findsOneWidget);
    expect(find.text('Змінити пароль'), findsOneWidget);
    expect(find.text(S.privacy), findsOneWidget);
    expect(find.text(S.resetToday), findsOneWidget);
    expect(find.byKey(const Key('export-backup')), findsNothing);
    expect(find.byKey(const Key('import-backup')), findsNothing);
    expect(
      find.text('Імпорт замінить усі дані на цьому телефоні.'),
      findsNothing,
    );

    await openParentSetting(tester, const Key('settings-backup'));
    expect(find.byKey(const Key('export-backup')), findsOneWidget);
    expect(find.byKey(const Key('import-backup')), findsOneWidget);
    expect(find.text('Експортувати'), findsOneWidget);
    expect(find.text('Імпортувати'), findsOneWidget);
  });

  testWidgets('import replace dialog warns that data will be replaced', (
    tester,
  ) async {
    final store = testStore(
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
      ],
    );
    await store.load();
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.cute,
          home: const ParentSettingsScreen(),
        ),
      ),
    );
    await tester.pump();
    await openParentSetting(tester, const Key('settings-backup'));

    await tester.tap(find.byKey(const Key('import-backup')));
    await tester.pumpAndSettle();
    expect(find.text(S.importReplaceTitle), findsOneWidget);
    expect(find.text(S.importReplaceBody), findsOneWidget);

    await tester.tap(find.text(S.cancel));
    await tester.pumpAndSettle();
    expect(find.text(S.importReplaceTitle), findsNothing);

    await tester.tap(find.byKey(const Key('import-backup')));
    await tester.pumpAndSettle();
    expect(find.text(S.importReplaceTitle), findsOneWidget);
    expect(find.text(S.importReplaceBody), findsOneWidget);
  });

  testWidgets('reset today dialog explains the new day', (tester) async {
    final store = testStore(
      tasks: const [
        HabitTask(
          id: 'bed',
          title: 'Застелити ліжко',
          points: 10,
          icon: 'bed',
          status: TaskStatus.verified,
        ),
        HabitTask(
          id: 'park',
          title: 'Прогулянка',
          points: 15,
          icon: 'walk',
          todayOnly: true,
        ),
      ],
    );
    await store.load();
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpParentSettings(tester, store);
    await openParentSetting(tester, const Key('settings-reset-today'));
    expect(find.text(S.resetTodayTitle), findsOneWidget);
    expect(find.text(S.resetTodayBody), findsOneWidget);

    await tester.tap(find.text(S.cancel));
    await tester.pumpAndSettle();
    expect(find.text(S.resetTodayTitle), findsNothing);
    expect(store.tasks.map((task) => task.id), ['bed', 'park']);
    expect(store.tasks.first.isVerified, isTrue);

    await openParentSetting(tester, const Key('settings-reset-today'));
    await tester.tap(find.byKey(const Key('reset-today-confirm')));
    await tester.pumpAndSettle();
    expect(find.text(S.resetTodayTitle), findsNothing);
    expect(find.text(S.resetTodayDone), findsOneWidget);
    expect(store.tasks.map((task) => task.id), ['bed']);
    expect(store.tasks.single.isPending, isTrue);
  });

  testWidgets('parent settings hides today-only tasks', (tester) async {
    final store = testStore(
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
        HabitTask(
          id: 'park',
          title: 'Прогулянка',
          points: 15,
          icon: 'walk',
          todayOnly: true,
          optional: true,
        ),
      ],
    );
    await store.load();

    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.cute,
          home: const ParentSettingsScreen(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Застелити ліжко'), findsNothing);
    expect(find.text('Щоденні додаткові завдання'), findsOneWidget);
    expect(find.text('Прогулянка'), findsNothing);

    await openParentSetting(tester, const Key('settings-daily-tasks'));
    expect(find.text('Застелити ліжко'), findsOneWidget);
    expect(find.text('Прогулянка'), findsNothing);
  });

  testWidgets('parent settings can add a daily optional task', (tester) async {
    final store = testStore(
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
      ],
    );
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.cute,
          home: const ParentSettingsScreen(),
        ),
      ),
    );
    await tester.pump();

    await openParentSetting(tester, const Key('settings-daily-optional-tasks'));
    await tester.tap(find.byKey(const Key('add-daily-optional-task')));
    await tester.pumpAndSettle();

    expect(find.text('Додати завдання'), findsOneWidget);
    await tester.enterText(
      find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          )
          .first,
      'Допомогти вдома',
    );
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Зберегти'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Допомогти вдома'), findsWidgets);
    expect(store.dailyOptionalTasks, hasLength(1));
    expect(store.dailyOptionalTasks.single.title, 'Допомогти вдома');
    expect(store.dailyOptionalTasks.single.optional, isTrue);
    expect(store.dailyOptionalTasks.single.todayOnly, isFalse);
    expect(store.dailyTasks, hasLength(1));
  });

  testWidgets('parent settings can add and remove points', (tester) async {
    final store = testStore(points: 20);
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.cute,
          home: const ParentSettingsScreen(),
        ),
      ),
    );
    await tester.pump();

    await openParentSetting(tester, const Key('settings-bonus-points'));
    expect(find.text('Зараз 20 балів'), findsOneWidget);
    expect(find.text('+10'), findsNothing);

    await tester.enterText(find.byKey(const Key('bonus-amount')), '12ab-3.5');
    await tester.pump();
    expect(
      tester
          .widget<TextField>(
            find.descendant(
              of: find.byKey(const Key('bonus-amount')),
              matching: find.byType(TextField),
            ),
          )
          .controller
          ?.text,
      '1235',
    );

    await tester.enterText(find.byKey(const Key('bonus-amount')), '10');
    await tester.pump();
    await tester.tap(find.text('Додати'));
    await tester.pumpAndSettle();
    expect(find.text(S.addPointsTitle), findsOneWidget);
    expect(store.totalPoints, 20);
    await tester.tap(find.byKey(const Key('bonus-confirm-add')));
    await tester.pumpAndSettle();
    expect(store.totalPoints, 30);
    expect(find.text('Зараз 30 балів'), findsOneWidget);
    expect(find.text('Нараховано 10 балів'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('bonus-amount')), '15');
    await tester.pump();
    await tester.tap(find.text('Зняти'));
    await tester.pumpAndSettle();
    expect(find.text(S.removePointsTitle), findsOneWidget);
    expect(store.totalPoints, 30);
    await tester.tap(find.byKey(const Key('bonus-confirm-remove')));
    await tester.pumpAndSettle();
    expect(store.totalPoints, 15);
    expect(find.text('Зараз 15 балів'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('bonus-amount')), '5');
    await tester.pump();
    await tester.tap(find.text('Додати'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.cancel));
    await tester.pumpAndSettle();
    expect(store.totalPoints, 15);
  });

  testWidgets('parent settings lists goals and can spend them', (tester) async {
    final store = testStore(
      points: 80,
      goals: const [
        RewardGoal(id: 'ice', title: 'Морозиво', cost: 50, icon: 'gift'),
      ],
    );
    await store.load();

    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.cute,
          home: const ParentSettingsScreen(),
        ),
      ),
    );
    await tester.pump();

    await openParentSetting(tester, const Key('settings-goals'));
    expect(find.text('Морозиво'), findsWidgets);
    expect(find.text('80 балів / 50 балів'), findsOneWidget);
    await tester.tap(find.text('Видати'));
    await tester.pumpAndSettle();

    expect(find.text(S.spendGoalTitle), findsOneWidget);
    expect(find.text('Видати «Морозиво» і списати бали?'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      findsNothing,
    );
    expect(store.totalPoints, 80);

    await tester.tap(find.text(S.cancel));
    await tester.pumpAndSettle();
    expect(find.text(S.spendGoalTitle), findsNothing);
    expect(store.totalPoints, 80);

    await tester.tap(find.text('Видати'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Видати'),
      ),
    );
    await tester.pumpAndSettle();

    expect(store.totalPoints, 30);
    expect(store.activeGoals, isEmpty);
    expect(store.completedGoals.single.id, 'ice');
    expect(find.text('Ціль отримано!'), findsOneWidget);
    expect(
      find.text('Поки немає цілей — додайте щось смачненьке.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('completed-goals')));
    await tester.pumpAndSettle();
    expect(find.text('Видані цілі'), findsOneWidget);
    expect(find.text('Морозиво'), findsOneWidget);
  });

  testWidgets('deleting a goal asks first', (tester) async {
    final store = testStore(
      goals: const [
        RewardGoal(id: 'ice', title: 'Морозиво', cost: 50, icon: 'gift'),
      ],
    );
    await store.load();
    await pumpParentSettings(tester, store);

    await openParentSetting(tester, const Key('settings-goals'));
    await tester.tap(find.text('Морозиво'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('goal-delete')));
    await tester.pumpAndSettle();
    expect(find.text(S.deleteGoalTitle), findsOneWidget);
    expect(store.goals.single.id, 'ice');
    await tester.tap(find.text(S.cancel).last);
    await tester.pumpAndSettle();
    expect(store.goals.single.id, 'ice');
    expect(find.text('Змінити ціль'), findsOneWidget);

    await tester.tap(find.byKey(const Key('goal-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('goal-delete-confirm')));
    await tester.pumpAndSettle();
    expect(store.goals, isEmpty);
    expect(find.text('Морозиво'), findsNothing);
  });

  testWidgets('task editor keeps delete away from cancel', (tester) async {
    final store = testStore(
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
      ],
    );
    await store.load();

    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.cute,
          home: const ParentSettingsScreen(),
        ),
      ),
    );
    await tester.pump();
    await openParentSetting(tester, const Key('settings-daily-tasks'));
    await tester.tap(find.text('Застелити ліжко').hitTestable());
    await tester.pumpAndSettle();

    expect(find.text('Змінити завдання'), findsOneWidget);
    expect(find.text('Назва'), findsOneWidget);
    expect(find.text('Видалити'), findsNothing);

    final delete = tester.getTopLeft(find.byIcon(Icons.delete_outline_rounded));
    final cancel = tester.getTopLeft(find.text('Скасувати'));
    expect(delete.dy, lessThan(cancel.dy));

    final dialog = tester.getSize(find.byType(AlertDialog));
    await tester.enterText(find.byType(TextField).first, 'Нова назва завдання');
    await tester.pump();
    expect(tester.getSize(find.byType(AlertDialog)), dialog);
  });

  testWidgets('deleting a task asks first', (tester) async {
    final store = testStore(
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
      ],
    );
    await store.load();
    await pumpParentSettings(tester, store);

    await openParentSetting(tester, const Key('settings-daily-tasks'));
    await tester.tap(find.text('Застелити ліжко').hitTestable());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('task-delete')));
    await tester.pumpAndSettle();
    expect(find.text(S.deleteTaskTitle), findsOneWidget);
    expect(store.dailyTasks.single.id, 'bed');
    await tester.tap(find.text(S.cancel).last);
    await tester.pumpAndSettle();
    expect(store.dailyTasks.single.id, 'bed');
    expect(find.text('Змінити завдання'), findsOneWidget);

    await tester.tap(find.byKey(const Key('task-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('task-delete-confirm')));
    await tester.pumpAndSettle();
    expect(store.dailyTasks, isEmpty);
    expect(find.text('Застелити ліжко'), findsNothing);
  });

  testWidgets('task editor can set recurring days', (tester) async {
    final monday = DateTime(2026, 8, 31);
    final store = testStore(now: () => monday);
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Color chipColor(int weekday) => tester
        .widget<Text>(
          find.descendant(
            of: find.byKey(Key('task-day-$weekday')),
            matching: find.byType(Text),
          ),
        )
        .style!
        .color!;

    await pumpParentSettings(tester, store);
    await openParentSetting(tester, const Key('settings-daily-optional-tasks'));
    await tester.tap(find.byKey(const Key('add-daily-optional-task')));
    await tester.pumpAndSettle();

    expect(find.text(S.taskDays), findsOneWidget);
    expect(chipColor(DateTime.monday), AppColors.pinkDark);
    expect(chipColor(DateTime.sunday), AppColors.pinkDark);

    await tester.tap(find.byKey(const Key('task-day-6')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('task-day-7')));
    await tester.pump();
    expect(chipColor(DateTime.saturday), AppColors.muted);
    expect(chipColor(DateTime.sunday), AppColors.muted);

    await tester.enterText(
      find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          )
          .first,
      'Допомогти вдома',
    );
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Зберегти'),
      ),
    );
    await tester.pumpAndSettle();

    expect(store.dailyOptionalTasks.single.title, 'Допомогти вдома');
    expect(store.dailyOptionalTasks.single.weekdays, [
      DateTime.monday,
      DateTime.tuesday,
      DateTime.wednesday,
      DateTime.thursday,
      DateTime.friday,
    ]);
    expect(store.extraTasks.single.title, 'Допомогти вдома');

    await tester.tap(find.text('Допомогти вдома').hitTestable());
    await tester.pumpAndSettle();
    expect(chipColor(DateTime.saturday), AppColors.muted);
    expect(chipColor(DateTime.monday), AppColors.pinkDark);

    await tester.tap(find.byKey(const Key('task-day-6')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('task-day-7')));
    await tester.pump();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Зберегти'),
      ),
    );
    await tester.pumpAndSettle();

    expect(store.dailyOptionalTasks.single.weekdays, isEmpty);
    expect(store.extraTasks.single.title, 'Допомогти вдома');
  });

  testWidgets('parent screen requires a day for new tasks', (tester) async {
    final store = testStore();
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpParentSettings(tester, store);
    await openParentSetting(tester, const Key('settings-daily-optional-tasks'));
    await tester.tap(find.byKey(const Key('add-daily-optional-task')));
    await tester.pumpAndSettle();

    FilledButton saveButton() => tester.widget<FilledButton>(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(FilledButton),
      ),
    );

    expect(saveButton().onPressed, isNotNull);

    for (var weekday = DateTime.monday; weekday <= DateTime.sunday; weekday++) {
      await tester.tap(find.byKey(Key('task-day-$weekday')));
    }
    await tester.pump();

    expect(find.text(S.chooseDay), findsOneWidget);
    expect(find.text(S.taskDays), findsNothing);
    expect(saveButton().onPressed, isNull);

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Зберегти'),
      ),
    );
    await tester.pump();
    expect(find.text(S.addTask), findsOneWidget);
    expect(store.dailyOptionalTasks, isEmpty);

    await tester.tap(find.byKey(const Key('task-day-3')));
    await tester.pump();
    expect(find.text(S.taskDays), findsOneWidget);
    expect(saveButton().onPressed, isNotNull);
  });

  testWidgets('task editor shows recurring days for today-only tasks', (
    tester,
  ) async {
    final store = testStore();
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.byKey(const Key('add-today-task')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('add-today-task')));
    await tester.pump();

    expect(
      find.text('Введи пароль, щоб додати завдання на сьогодні'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField), '4826');
    await tester.tap(find.text('Перевірити'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Додати завдання'), findsOneWidget);
    expect(find.text(S.onlyToday), findsOneWidget);
    expect(find.text(S.taskDays), findsNothing);
    expect(find.byKey(const Key('task-day-1')), findsOneWidget);
    expect(find.byKey(const Key('task-day-7')), findsOneWidget);
    expect(
      tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const Key('task-day-1')),
              matching: find.byType(Text),
            ),
          )
          .style
          ?.color,
      AppColors.muted,
    );
  });

  testWidgets('home adds one-off tasks unless days are picked', (tester) async {
    final store = testStore();
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    await tester.tap(find.byKey(const Key('add-daily-task')));
    await tester.pump();
    expect(find.text(S.addDailyTaskPrompt), findsOneWidget);

    await tester.enterText(find.byType(TextField), '4826');
    await tester.tap(find.text('Перевірити'));
    await tester.pump();
    await tester.pump();

    expect(find.text(S.addTask), findsOneWidget);
    expect(find.text(S.onlyToday), findsOneWidget);
    expect(find.text(S.taskDays), findsNothing);
    expect(
      tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const Key('task-day-1')),
              matching: find.byType(Text),
            ),
          )
          .style
          ?.color,
      AppColors.muted,
    );

    await tester.enterText(find.byType(TextField).first, 'Полити квіти');
    await tester.tap(find.text('Зберегти'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(store.tasks.single.todayOnly, isTrue);
    expect(store.tasks.single.weekdays, isEmpty);
    expect(store.todayDailyTasks.single.title, 'Полити квіти');
    expect(store.extraTasks, isEmpty);
    expect(find.text('Полити квіти'), findsOneWidget);

    await tester.tap(find.byKey(const Key('add-daily-task')));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '4826');
    await tester.tap(find.text('Перевірити'));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(const Key('task-day-1')));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'Кормити кота');
    await tester.tap(find.text('Зберегти'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final recurring = store.tasks.singleWhere(
      (task) => task.title == 'Кормити кота',
    );
    expect(recurring.todayOnly, isFalse);
    expect(recurring.weekdays, [DateTime.monday]);
    expect(store.dailyTasks.single.title, 'Кормити кота');
    expect(store.extraTasks, isEmpty);
  });

  testWidgets('first launch walks parents through setup once', (tester) async {
    final reminders = InMemoryReminderScheduler();
    final store = testStore(password: null, reminders: reminders);
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    expect(find.text('Привіт! Я Аксо.'), findsOneWidget);
    expect(
      find.text(
        'Цей розділ — для мами і тата. Тут ви налаштуєте додаток, перш ніж віддати телефон дитині.',
      ),
      findsOneWidget,
    );
    expect(store.needsOnboarding, isTrue);

    await tester.tap(find.text('Далі'));
    await tester.pump();

    await tester.enterText(find.byType(TextField).at(1), 'mama');
    await tester.enterText(find.byType(TextField).at(2), 'mama');
    await tester.tap(find.text('Далі'));
    await tester.pump();

    expect(find.text('За що збираємо бали?'), findsOneWidget);
    expect(store.parentPassword, isNull);

    await tester.tap(find.byKey(const Key('onboarding-add-goal')));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'Морозиво');
    await tester.tap(find.text('Зберегти'));
    await tester.pump();
    expect(find.text('Морозиво'), findsOneWidget);

    await tester.tap(find.text('Далі'));
    await tester.pump();
    expect(find.text('Усе готово!'), findsOneWidget);
    expect(
      find.text(
        'Налаштування завершено. Далі Аксо — для дитини: завдання, ігри й цілі. Батьківський розділ можна захистити паролем.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Зрозуміло'));
    await tester.pump();

    expect(store.parentPassword, 'mama');
    expect(store.totalPoints, 50);
    expect(store.onboardingComplete, isTrue);
    expect(store.needsOnboarding, isFalse);
    expect(store.goals.single.title, 'Морозиво');
    expect(store.history.activatedOn, todayStamp());

    expect(find.text(S.remindersExplainTitle), findsOneWidget);
    expect(find.text(S.remindersExplainBody), findsOneWidget);
    await tester.tap(find.byKey(const Key('onboarding-reminders-allow')));
    await tester.pump();

    expect(reminders.requestCount, 1);
    expect(find.text('Завдання на сьогодні'), findsOneWidget);
    expect(find.text('Морозиво'), findsOneWidget);
  });

  testWidgets('onboarding asks to allow reminders once', (tester) async {
    final reminders = InMemoryReminderScheduler();
    final store = testStore(password: null, reminders: reminders);
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();
    expect(reminders.requestCount, 0);

    await tester.tap(find.text('Далі'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).at(1), 'mama');
    await tester.enterText(find.byType(TextField).at(2), 'mama');
    await tester.tap(find.text('Далі'));
    await tester.pump();
    await tester.tap(find.text('Далі'));
    await tester.pump();
    await tester.tap(find.text('Зрозуміло'));
    await tester.pump();

    expect(find.text(S.remindersExplainTitle), findsOneWidget);
    expect(reminders.requestCount, 0);

    await tester.tap(find.text(S.remindersLater));
    await tester.pump();
    expect(reminders.requestCount, 0);
    expect(find.text('Завдання на сьогодні'), findsOneWidget);
    expect(store.eveningReminderEnabled, isTrue);
  });

  testWidgets('first launch can skip the parent password', (tester) async {
    final store = testStore(password: null);
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    await tester.tap(find.text('Далі'));
    await tester.pump();

    expect(find.text('Без пароля'), findsNothing);
    await tester.tap(find.text('Далі'));
    await tester.pump();
    expect(find.text('Без пароля?'), findsOneWidget);
    expect(
      find.text(
        'Можна продовжити без пароля. Його можна створити пізніше в батьківському розділі.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('onboarding-skip-password')));
    await tester.pump();

    expect(find.text('За що збираємо бали?'), findsOneWidget);
    expect(store.parentPassword, isNull);

    await tester.tap(find.text('Далі'));
    await tester.pump();
    await tester.tap(find.text('Зрозуміло'));
    await tester.pump();

    expect(find.text(S.remindersExplainTitle), findsOneWidget);
    await tester.tap(find.byKey(const Key('onboarding-reminders-allow')));
    await tester.pump();

    expect(store.hasParentPassword, isFalse);
    expect(store.parentPassword, '');
    expect(store.totalPoints, 50);
    expect(store.onboardingComplete, isTrue);
    expect(store.history.activatedOn, todayStamp());
    expect(find.text('Завдання на сьогодні'), findsOneWidget);
  });

  testWidgets('home shows a streak badge after consecutive full days', (
    tester,
  ) async {
    final clock = DateTime(2026, 8, 27);
    final store = testStore(
      now: () => clock,
      history: const DayHistory(
        activatedOn: '2026-08-25',
        days: {
          '2026-08-26': DayProgress(day: '2026-08-26', completed: 1, total: 1),
        },
      ),
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
      ],
    );
    await store.load();

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    expect(find.byKey(const Key('streak-badge')), findsOneWidget);
    expect(find.text('1 день поспіль'), findsOneWidget);
  });

  testWidgets('home hides the streak badge when there is no streak', (
    tester,
  ) async {
    final store = testStore(
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
      ],
    );
    await store.load();

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    expect(find.byKey(const Key('streak-badge')), findsNothing);
  });

  testWidgets('home calendar shows the current month', (tester) async {
    final store = testStore(
      tasks: const [
        HabitTask(
          id: 'bed',
          title: 'Застелити ліжко',
          points: 10,
          icon: 'bed',
          status: TaskStatus.verified,
        ),
      ],
    );
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();
    final now = DateTime.now();
    await tester.scrollUntilVisible(
      find.text(S.monthTitle(now.year, now.month)),
      300,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.text(S.monthTitle(now.year, now.month)), findsOneWidget);
    expect(find.text(S.calendarFull), findsOneWidget);
    expect(find.text(S.calendarPartial), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsWidgets);
  });

  testWidgets('calendar opens yesterday so a missed task can be completed', (
    tester,
  ) async {
    final clock = DateTime(2026, 8, 27);
    final store = HabitStore(
      pointsRepo: InMemoryPointsRepository(),
      taskRepo: InMemoryTaskRepository(
        const TaskSnapshot(
          day: '2026-08-27',
          tasks: [
            HabitTask(
              id: 'bed',
              title: 'Застелити ліжко',
              points: 10,
              icon: 'bed',
            ),
          ],
        ),
        days: {
          '2026-08-26': const TaskSnapshot(
            day: '2026-08-26',
            tasks: [
              HabitTask(
                id: 'teeth',
                title: 'Почистити зуби',
                points: 10,
                icon: 'hygiene',
              ),
            ],
          ),
        },
      ),
      parentAuth: InMemoryParentAuth('4826'),
      gamePlays: InMemoryGamePlaysRepository(),
      goalRepo: InMemoryGoalRepository(),
      historyRepo: InMemoryDayHistoryRepository(
        const DayHistory(activatedOn: '2026-08-26'),
      ),
      celebrateFor: Duration.zero,
      now: () => clock,
    );
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.byKey(const Key('cal-2026-08-26')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byKey(const Key('cal-2026-08-26')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('cal-2026-08-26')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(S.tasksForDay('2026-08-26')), findsOneWidget);
    expect(find.text('Почистити зуби'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('day-tasks-2026-08-26')),
        matching: find.text(S.done),
      ),
    );
    await tester.pump();
    expect(store.tasksOn('2026-08-26').single.isSubmitted, isTrue);
  });

  testWidgets('calendar day sheet shows a saved highlight near the top', (
    tester,
  ) async {
    final clock = DateTime(2026, 8, 27);
    final store = HabitStore(
      pointsRepo: InMemoryPointsRepository(),
      taskRepo: InMemoryTaskRepository(
        const TaskSnapshot(
          day: '2026-08-27',
          tasks: [
            HabitTask(
              id: 'bed',
              title: 'Застелити ліжко',
              points: 10,
              icon: 'bed',
            ),
          ],
        ),
        days: {
          '2026-08-26': const TaskSnapshot(
            day: '2026-08-26',
            tasks: [
              HabitTask(
                id: 'teeth',
                title: 'Почистити зуби',
                points: 10,
                icon: 'hygiene',
              ),
            ],
          ),
        },
      ),
      parentAuth: InMemoryParentAuth('4826'),
      gamePlays: InMemoryGamePlaysRepository(),
      goalRepo: InMemoryGoalRepository(),
      historyRepo: InMemoryDayHistoryRepository(
        const DayHistory(
          activatedOn: '2026-08-26',
          highlights: {'2026-08-26': 'Побачив веселку'},
        ),
      ),
      celebrateFor: Duration.zero,
      now: () => clock,
    );
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.byKey(const Key('cal-2026-08-26')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byKey(const Key('cal-2026-08-26')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('cal-2026-08-26')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('day-highlight')), findsOneWidget);
    expect(find.text(S.dayHighlightHeading), findsOneWidget);
    expect(find.text('Побачив веселку'), findsOneWidget);
    expect(find.byKey(const Key('day-highlight-dialog')), findsNothing);
    expect(
      tester.getTopLeft(find.byKey(const Key('day-highlight'))).dy,
      lessThan(tester.getTopLeft(find.text('Почистити зуби')).dy),
    );
  });

  testWidgets('completing a past day asks about that day before the bonus', (
    tester,
  ) async {
    final clock = DateTime(2026, 8, 27);
    final store = HabitStore(
      pointsRepo: InMemoryPointsRepository(),
      taskRepo: InMemoryTaskRepository(
        const TaskSnapshot(
          day: '2026-08-27',
          tasks: [
            HabitTask(
              id: 'bed',
              title: 'Застелити ліжко',
              points: 10,
              icon: 'bed',
            ),
          ],
        ),
        days: {
          '2026-08-26': const TaskSnapshot(
            day: '2026-08-26',
            tasks: [
              HabitTask(
                id: 'teeth',
                title: 'Почистити зуби',
                points: 10,
                icon: 'hygiene',
                status: TaskStatus.submitted,
              ),
            ],
          ),
        },
      ),
      parentAuth: InMemoryParentAuth('4826'),
      gamePlays: InMemoryGamePlaysRepository(),
      goalRepo: InMemoryGoalRepository(),
      historyRepo: InMemoryDayHistoryRepository(
        const DayHistory(activatedOn: '2026-08-26'),
      ),
      celebrateFor: Duration.zero,
      now: () => clock,
    );
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.byKey(const Key('cal-2026-08-26')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byKey(const Key('cal-2026-08-26')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('cal-2026-08-26')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('day-tasks-2026-08-26')),
        matching: find.text(S.verify),
      ),
    );
    await tester.pump();
    await tester.enterText(find.byType(TextField), '4826');
    await tester.tap(find.text(S.verify).last);
    await tester.pump();
    await tester.tap(find.text(S.awardPoints));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('day-highlight-dialog')), findsOneWidget);
    expect(find.text(S.dayHighlightThatDay), findsOneWidget);
    expect(find.text(S.dayHighlightToday), findsNothing);
    expect(find.byKey(const Key('completion-bonus-dialog')), findsNothing);

    await tester.enterText(
      find.byKey(const Key('day-highlight-field')),
      'Побачив веселку',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('day-highlight-save')));
    await tester.pump();
    await tester.pump();

    expect(store.highlightOn('2026-08-26'), 'Побачив веселку');
    expect(find.byKey(const Key('completion-bonus-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const Key('completion-bonus-ok')));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('day-highlight')), findsOneWidget);
    expect(find.text('Побачив веселку'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const Key('day-highlight'))).dy,
      lessThan(tester.getTopLeft(find.text('Почистити зуби')).dy),
    );
  });

  testWidgets('home shows goal progress until it can be spent', (tester) async {
    final store = testStore(
      points: 20,
      goals: const [
        RewardGoal(id: 'ice', title: 'Морозиво', cost: 50, icon: 'gift'),
      ],
    );
    await store.load();

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    expect(find.text('Цілі'), findsOneWidget);
    expect(find.text('Морозиво'), findsOneWidget);
    expect(find.text('20 балів / 50 балів'), findsOneWidget);
    expect(find.text('Ще 30 балів'), findsOneWidget);
    expect(find.text('Можна отримати!'), findsNothing);

    await store.pointsRepo.setTotal(50);
    store.totalPoints = 50;
    store.notifyListeners();
    await tester.pump();
    expect(find.text('50 балів / 50 балів'), findsOneWidget);
    expect(find.text('Можна отримати!'), findsOneWidget);

    await tester.tap(find.text('Морозиво'));
    await tester.pump();
    expect(find.text('Видати цю ціль і списати бали?'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '4826');
    await tester.tap(find.text('Перевірити'));
    await tester.pump();
    await tester.pump();

    expect(find.text(S.spendGoalTitle), findsOneWidget);
    expect(store.totalPoints, 50);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Видати'),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(store.totalPoints, 0);
    expect(store.activeGoals, isEmpty);
    expect(store.completedGoals.single.id, 'ice');
    expect(find.text('Морозиво'), findsNothing);
  });

  testWidgets('home shows all goals without the parent password', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = testStore(
      points: 20,
      password: '4826',
      goals: const [
        RewardGoal(id: 'ice', title: 'Морозиво', cost: 50, icon: 'gift'),
        RewardGoal(
          id: 'park',
          title: 'Парк',
          cost: 100,
          icon: 'walk',
          completedOn: '2026-12-10',
        ),
      ],
    );
    await store.load();

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    expect(find.text(S.goals), findsOneWidget);
    expect(find.text('Морозиво'), findsOneWidget);
    expect(find.text('Парк'), findsNothing);
    expect(find.text(S.showAllGoals), findsOneWidget);

    await tester.tap(find.byKey(const Key('all-goals')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text(S.parentTitle), findsNothing);
    expect(find.text(S.allGoals), findsOneWidget);
    expect(find.text(S.activeGoals), findsOneWidget);
    expect(find.text(S.completedGoals), findsOneWidget);
    expect(find.byKey(const Key('all-goal-ice')), findsOneWidget);
    expect(find.byKey(const Key('completed-goal-park')), findsOneWidget);
    expect(find.text(S.completedGoalOn('2026-12-10')), findsOneWidget);
  });

  testWidgets('home still offers goals when every goal was redeemed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = testStore(
      goals: const [
        RewardGoal(
          id: 'ice',
          title: 'Морозиво',
          cost: 50,
          icon: 'gift',
          completedOn: '2026-12-10',
        ),
      ],
    );
    await store.load();

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    expect(find.text(S.goals), findsOneWidget);
    expect(find.text(S.showAllGoals), findsOneWidget);
    expect(find.text('Морозиво'), findsNothing);

    await tester.tap(find.byKey(const Key('all-goals')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(S.allGoals), findsOneWidget);
    expect(find.byKey(const Key('completed-goal-ice')), findsOneWidget);
    expect(find.text(S.completedGoalOn('2026-12-10')), findsOneWidget);
  });

  testWidgets('completion bonus dialog names the streak points', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            return Column(
              children: [
                TextButton(
                  onPressed: () => showCompletionBonusDialog(
                    context,
                    points: 13,
                    streakPoints: 3,
                  ),
                  child: const Text('both'),
                ),
                TextButton(
                  onPressed: () => showCompletionBonusDialog(
                    context,
                    points: 3,
                    streakPoints: 3,
                  ),
                  child: const Text('streak'),
                ),
              ],
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('both'));
    await tester.pump();
    expect(find.text('+10 балів'), findsOneWidget);
    expect(find.text('+3 бали за серію'), findsOneWidget);
    expect(find.byKey(const Key('completion-bonus-streak')), findsOneWidget);
    expect(find.text('Аксо пишається тобою! Ось ще 13 балів.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('completion-bonus-ok')));
    await tester.pump();

    await tester.tap(find.text('streak'));
    await tester.pump();
    expect(find.text('+3 бали'), findsNothing);
    expect(find.text('+3 бали за серію'), findsOneWidget);
    expect(find.text('Аксо пишається тобою! Ось ще 3 бали.'), findsOneWidget);
  });

  testWidgets('home shows points and todays tasks', (tester) async {
    final store = testStore(
      points: 42,
      tasks: const [
        HabitTask(
          id: 'teeth',
          title: 'Почистити зуби',
          points: 10,
          icon: 'hygiene',
        ),
      ],
    );
    await store.load();

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    expect(find.text('42'), findsOneWidget);
    expect(find.text('Почистити зуби'), findsOneWidget);
    expect(find.text('Завдання на сьогодні'), findsOneWidget);
    expect(find.text('0 / 10 балів'), findsOneWidget);

    final bubbleSize = tester.getSize(find.byType(SpeechBubble));

    await tester.drag(find.byType(Scrollable).first, const Offset(0, -80));
    await tester.pump();
    await tester.tap(find.text('Зробив!'));
    await tester.pump();
    expect(find.text('Чекає маму чи тата'), findsOneWidget);
    expect(store.totalPoints, 42);
    expect(tester.getSize(find.byType(SpeechBubble)), bubbleSize);

    await tester.tap(find.text('Перевірити'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '4826');
    await tester.tap(find.text('Перевірити').last);
    await tester.pump();
    await tester.tap(find.text('Нарахувати бали'));
    await tester.pump();
    await tester.pump();
    expect(store.totalPoints, 63);
    expect(find.byKey(const Key('day-highlight-dialog')), findsOneWidget);
    expect(find.text(S.dayHighlightToday), findsOneWidget);
    expect(find.byKey(const Key('completion-bonus-dialog')), findsNothing);
    await tester.tap(find.byKey(const Key('day-highlight-skip')));
    await tester.pump();
    await tester.pump();
    expect(store.highlightOn(todayStamp()), isNull);
    expect(find.byKey(const Key('completion-bonus-dialog')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('completion-bonus-dialog')),
        matching: find.text('+10 балів'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('completion-bonus-dialog')),
        matching: find.text('+1 бал за серію'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('completion-bonus-ok')));
    await tester.pump();
    expect(find.text('Підтверджено'), findsOneWidget);
    expect(find.text('10 / 10 балів'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Множення'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Множення'), findsOneWidget);
    expect(find.text('Правопис'), findsOneWidget);
    expect(find.text('Англійська'), findsNothing);
    expect(find.byKey(const Key('all-games')), findsOneWidget);
  });

  testWidgets('saving today highlight still shows the bonus dialog', (
    tester,
  ) async {
    final store = testStore(
      tasks: const [
        HabitTask(
          id: 'bed',
          title: 'Застелити ліжко',
          points: 10,
          icon: 'bed',
          status: TaskStatus.submitted,
        ),
      ],
    );
    await store.load();

    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    await tester.tap(find.text(S.verify));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '4826');
    await tester.tap(find.text(S.verify).last);
    await tester.pump();
    await tester.tap(find.text(S.awardPoints));
    await tester.pump();
    await tester.pump();

    expect(find.text(S.dayHighlightToday), findsOneWidget);
    expect(find.byKey(const Key('day-highlight-save')), findsOneWidget);
    final field = tester.getRect(find.byKey(const Key('day-highlight-field')));
    final skip = tester.getRect(find.byKey(const Key('day-highlight-skip')));
    final save = tester.getRect(find.byKey(const Key('day-highlight-save')));
    expect(skip.left, field.left);
    expect(save.right, field.right);
    expect(skip.right, lessThan(save.left));
    expect(skip.width, save.width);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('day-highlight-save')))
          .onPressed,
      isNull,
    );
    await tester.enterText(
      find.byKey(const Key('day-highlight-field')),
      '  Пограв з котом  ',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('day-highlight-save')));
    await tester.pump();
    await tester.pump();

    expect(store.highlightOn(todayStamp()), 'Пограв з котом');
    expect(find.byKey(const Key('completion-bonus-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const Key('completion-bonus-ok')));
    await tester.pump();
  });

  testWidgets('no good-thing prompt when today already has a note', (
    tester,
  ) async {
    final store = testStore(
      tasks: const [
        HabitTask(
          id: 'bed',
          title: 'Застелити ліжко',
          points: 10,
          icon: 'bed',
          status: TaskStatus.submitted,
        ),
      ],
      history: DayHistory(highlights: {todayStamp(): 'Already written'}),
    );
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    await tester.tap(find.text(S.verify));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '4826');
    await tester.tap(find.text(S.verify).last);
    await tester.pump();
    await tester.tap(find.text(S.awardPoints));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('day-highlight-dialog')), findsNothing);
    expect(find.text(S.dayHighlightToday), findsNothing);
    expect(find.byKey(const Key('completion-bonus-dialog')), findsOneWidget);
    expect(store.highlightOn(todayStamp()), 'Already written');
  });

  testWidgets('all-done highlight asks even when no bonus is awarded', (
    tester,
  ) async {
    final store = testStore(
      completionBonusEnabled: false,
      streakBonusEnabled: false,
      tasks: const [
        HabitTask(
          id: 'bed',
          title: 'Застелити ліжко',
          points: 10,
          icon: 'bed',
          status: TaskStatus.submitted,
        ),
      ],
    );
    await store.load();

    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    await tester.tap(find.text(S.verify));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '4826');
    await tester.tap(find.text(S.verify).last);
    await tester.pump();
    await tester.tap(find.text(S.awardPoints));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('day-highlight-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const Key('day-highlight-skip')));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('completion-bonus-dialog')), findsNothing);
    expect(store.highlightOn(todayStamp()), isNull);
    expect(store.totalPoints, 10);
  });

  testWidgets('day highlight buttons fit their labels on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.cute,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => showDayHighlightDialog(context, today: true),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final skip = tester.getRect(find.byKey(const Key('day-highlight-skip')));
    final save = tester.getRect(find.byKey(const Key('day-highlight-save')));
    final skipLabel = tester.getRect(find.text(S.dayHighlightSkip));
    final saveLabel = tester.getRect(find.text(S.save));

    expect(skip.width, save.width);
    // A wrapped label would be at least two 16px lines tall.
    expect(skipLabel.height, lessThan(30));
    expect(saveLabel.height, lessThan(30));
    expect(skipLabel.width, lessThanOrEqualTo(skip.width));
    expect(saveLabel.width, lessThanOrEqualTo(save.width));
  });

  testWidgets('turning off the day highlight skips the prompt', (tester) async {
    final store = testStore(
      dayHighlightEnabled: false,
      tasks: const [
        HabitTask(
          id: 'bed',
          title: 'Застелити ліжко',
          points: 10,
          icon: 'bed',
          status: TaskStatus.submitted,
        ),
      ],
    );
    await store.load();

    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    await tester.tap(find.text(S.verify));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '4826');
    await tester.tap(find.text(S.verify).last);
    await tester.pump();
    await tester.tap(find.text(S.awardPoints));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('day-highlight-dialog')), findsNothing);
    expect(store.highlightOn(todayStamp()), isNull);
    expect(find.byKey(const Key('completion-bonus-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const Key('completion-bonus-ok')));
    await tester.pump();
  });

  testWidgets('home hides approve-completed until a daily task is waiting', (
    tester,
  ) async {
    final store = testStore(
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
      ],
    );
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    expect(find.byKey(const Key('approve-completed')), findsNothing);

    await tester.tap(find.text('Зробив!'));
    await tester.pump();

    expect(find.byKey(const Key('approve-completed')), findsOneWidget);
    expect(find.text('Підтвердити виконані'), findsOneWidget);
  });

  testWidgets('home approves every waiting daily task after one password', (
    tester,
  ) async {
    final store = testStore(
      tasks: const [
        HabitTask(
          id: 'bed',
          title: 'Застелити ліжко',
          points: 10,
          icon: 'bed',
          status: TaskStatus.submitted,
        ),
        HabitTask(
          id: 'teeth',
          title: 'Почистити зуби',
          points: 5,
          icon: 'hygiene',
          status: TaskStatus.submitted,
        ),
        HabitTask(
          id: 'toys',
          title: 'Прибрати іграшки',
          points: 8,
          icon: 'star',
        ),
        HabitTask(
          id: 'help',
          title: 'Допомогти вдома',
          points: 8,
          icon: 'star',
          optional: true,
          status: TaskStatus.submitted,
        ),
      ],
    );
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    await tester.scrollUntilVisible(
      find.byKey(const Key('approve-completed')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('approve-completed')));
    await tester.pump();
    expect(
      find.text('Введи пароль, щоб підтвердити виконані завдання'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField), '4826');
    await tester.tap(find.text('Перевірити').last);
    await tester.pump();
    await tester.pump();
    expect(find.text(S.approveCompletedTitle), findsOneWidget);
    expect(store.totalPoints, 0);
    await tester.tap(find.text(S.cancel));
    await tester.pump();
    await tester.pump();
    expect(store.totalPoints, 0);
    expect(find.byKey(const Key('approve-completed')), findsOneWidget);

    await tester.tap(find.byKey(const Key('approve-completed')));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '4826');
    await tester.tap(find.text('Перевірити').last);
    await tester.pump();
    await tester.pump();
    expect(find.text(S.approveCompletedTitle), findsOneWidget);
    await tester.tap(find.byKey(const Key('approve-completed-confirm')));
    await tester.pump();
    await tester.pump();

    expect(find.text('Нарахувати бали'), findsNothing);
    expect(store.tasks[0].isVerified, isTrue);
    expect(store.tasks[1].isVerified, isTrue);
    expect(store.tasks[2].isPending, isTrue);
    expect(store.tasks[3].isSubmitted, isTrue);
    expect(store.totalPoints, 15);
    expect(find.byKey(const Key('approve-completed')), findsNothing);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
    await tester.pump();
    expect(find.text('Підтверджено'), findsAtLeastNWidgets(1));
  });

  testWidgets(
    'complete-all shows the bonus dialog when its button unmounts mid-verify',
    (tester) async {
      final bonusGate = Completer<void>();
      final store = testStore(
        pointsRepo: _BonusGatedPointsRepository(
          InMemoryPointsRepository(0),
          bonusGate.future,
        ),
        tasks: const [
          HabitTask(
            id: 'a',
            title: 'Перше',
            points: 5,
            icon: 'star',
            status: TaskStatus.submitted,
          ),
          HabitTask(
            id: 'b',
            title: 'Друге',
            points: 5,
            icon: 'bed',
            status: TaskStatus.submitted,
          ),
        ],
      );
      await store.load();
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(AxolotlApp(store: store));
      await tester.pump();

      await tester.scrollUntilVisible(
        find.byKey(const Key('approve-completed')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      // Approving the last waiting tasks removes the button while the bonus
      // award is still pending, unmounting its context. The dialog must still
      // show once the bonus lands.
      final buttonContext = tester.element(
        find.byKey(const Key('approve-completed')),
      );
      await tester.tap(find.byKey(const Key('approve-completed')));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '4826');
      await tester.tap(find.text('Перевірити').last);
      await tester.pump();
      await tester.pump();
      expect(find.text(S.approveCompletedTitle), findsOneWidget);
      await tester.tap(find.byKey(const Key('approve-completed-confirm')));
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(store.tasks.every((task) => task.isVerified), isTrue);
      expect(buttonContext.mounted, isFalse);

      bonusGate.complete();
      await tester.pump();
      await tester.pump();
      expect(store.totalPoints, 21);
      expect(find.byKey(const Key('day-highlight-dialog')), findsOneWidget);
      await tester.tap(find.byKey(const Key('day-highlight-skip')));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('completion-bonus-dialog')), findsOneWidget);

      await tester.tap(find.byKey(const Key('completion-bonus-ok')));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('completion-bonus-dialog')), findsNothing);
    },
  );

  testWidgets('home points label opens bonus screen after parent password', (
    tester,
  ) async {
    final store = testStore(points: 42);
    await store.load();

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    await tester.tap(find.byKey(const Key('points-label')));
    await tester.pump();
    expect(
      find.text('Введи пароль, щоб нарахувати або зняти бали'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField), '4826');
    await tester.tap(find.text('Перевірити'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Бонус і штраф'), findsOneWidget);
    expect(find.text('Зараз 42 бали'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('bonus-amount')), '8');
    await tester.pump();
    await tester.tap(find.text('Додати'));
    await tester.pumpAndSettle();
    expect(find.text(S.addPointsTitle), findsOneWidget);
    await tester.tap(find.byKey(const Key('bonus-confirm-add')));
    await tester.pumpAndSettle();
    expect(store.totalPoints, 50);
    expect(find.text('Нараховано 8 балів'), findsAtLeastNWidgets(1));
  });

  testWidgets('home shows strikes and parent can add one after password', (
    tester,
  ) async {
    final store = testStore(points: 30);
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    await tester.scrollUntilVisible(
      find.byKey(const Key('add-strike')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byKey(const Key('add-strike')));
    await tester.pump();
    expect(find.text('Страйки'), findsOneWidget);
    expect(find.text('0 з 3'), findsOneWidget);

    await tester.tap(find.byKey(const Key('add-strike')));
    await tester.pump();
    expect(find.text('Введи пароль, щоб дати страйк'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '4826');
    await tester.tap(find.text('Перевірити'));
    await tester.pump();
    await tester.pump();

    expect(store.strikes, 1);
    expect(find.text('1 з 3'), findsOneWidget);
    expect(find.text('Страйк 1 з 3'), findsAtLeastNWidgets(1));
  });

  testWidgets('third home strike applies the penalty', (tester) async {
    final store = testStore(points: 30, strikes: 2);
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.byKey(const Key('add-strike')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byKey(const Key('add-strike')));
    await tester.pump();
    expect(find.text('2 з 3'), findsOneWidget);

    await tester.tap(find.byKey(const Key('add-strike')));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '4826');
    await tester.tap(find.text('Перевірити'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Третій страйк'), findsOneWidget);
    expect(
      find.text('Це зніме 10 балів у дитини. Продовжити?'),
      findsOneWidget,
    );
    await tester.tap(find.text('Скасувати'));
    await tester.pump();
    expect(store.strikes, 2);
    expect(store.totalPoints, 30);

    await tester.tap(find.byKey(const Key('add-strike')));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '4826');
    await tester.tap(find.text('Перевірити'));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Продовжити'));
    await tester.pump();
    await tester.pump();

    expect(store.strikes, 3);
    expect(store.totalPoints, 20);
    expect(find.text('3 з 3'), findsOneWidget);
    expect(find.text('Три страйки! Знято 10 балів'), findsAtLeastNWidgets(1));
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('add-strike')))
          .onPressed,
      isNull,
    );
  });

  testWidgets('parent settings can change penalty amount and clear strikes', (
    tester,
  ) async {
    final store = testStore(points: 20, strikes: 2, penaltyPoints: 10);
    await store.load();
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.cute,
          home: const ParentSettingsScreen(),
        ),
      ),
    );
    await tester.pump();

    await openParentSetting(tester, const Key('penalty-settings'));
    expect(find.text('Штраф за страйки'), findsWidgets);
    expect(find.text('Страйки: 2 з 3'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('penalty-amount')), '15');
    await tester.pump();
    await tester.tap(find.byKey(const Key('save-penalty')));
    await tester.pumpAndSettle();
    expect(store.penaltyPoints, 15);
    expect(find.text('Штраф збережено'), findsAtLeastNWidgets(1));

    await openParentSetting(tester, const Key('penalty-settings'));
    await tester.tap(find.byKey(const Key('clear-strikes')));
    await tester.pumpAndSettle();
    expect(find.text(S.clearStrikesTitle), findsOneWidget);
    expect(store.strikes, 2);
    await tester.tap(find.text(S.cancel));
    await tester.pumpAndSettle();
    expect(store.strikes, 2);

    await tester.tap(find.byKey(const Key('clear-strikes')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('clear-strikes-confirm')));
    await tester.pumpAndSettle();
    expect(store.strikes, 0);
    expect(find.text('Страйки скинуто'), findsAtLeastNWidgets(1));
  });

  testWidgets('parent settings can change game rounds and rest time', (
    tester,
  ) async {
    final store = testStore();
    await store.load();
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.cute,
          home: const ParentSettingsScreen(),
        ),
      ),
    );
    await tester.pump();

    await openParentSetting(tester, const Key('game-limit-settings'));
    expect(find.text('Ліміт ігор'), findsWidgets);

    await tester.enterText(find.byKey(const Key('game-limit-rounds')), '3');
    await tester.enterText(find.byKey(const Key('game-limit-rest')), '30');
    await tester.pump();
    await tester.tap(find.byKey(const Key('save-game-limit')));
    await tester.pumpAndSettle();
    expect(store.rewardedPlays, 3);
    expect(store.playLimitMinutes, 30);
    expect(find.text('Ліміт ігор збережено'), findsAtLeastNWidgets(1));
  });

  testWidgets('parent settings can turn off the game limit', (tester) async {
    final store = testStore();
    await store.load();
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.cute,
          home: const ParentSettingsScreen(),
        ),
      ),
    );
    await tester.pump();

    await openParentSetting(tester, const Key('game-limit-settings'));
    expect(store.gameLimitEnabled, isTrue);

    TextField roundsField() {
      return tester.widget<TextField>(
        find.descendant(
          of: find.byKey(const Key('game-limit-rounds')),
          matching: find.byType(TextField),
        ),
      );
    }

    expect(roundsField().enabled, isTrue);
    await tester.tap(find.byKey(const Key('game-limit-enabled')));
    await tester.pump();
    expect(roundsField().enabled, isFalse);
    await tester.tap(find.byKey(const Key('save-game-limit')));
    await tester.pumpAndSettle();
    expect(store.gameLimitEnabled, isFalse);
    expect(find.text('Ліміт ігор збережено'), findsAtLeastNWidgets(1));
    expect(find.text(S.off), findsOneWidget);
  });

  testWidgets('parent settings can change completion bonus', (tester) async {
    final store = testStore();
    await store.load();
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.cute,
          home: const ParentSettingsScreen(),
        ),
      ),
    );
    await tester.pump();

    await openParentSetting(tester, const Key('completion-bonus-settings'));
    expect(find.text('Бонус за всі завдання'), findsWidgets);
    expect(store.completionBonusEnabled, isTrue);
    expect(store.completionBonusPoints, 10);
    expect(store.streakBonusEnabled, isTrue);
    expect(store.streakBonusMaxPoints, 20);

    TextField amountField() {
      return tester.widget<TextField>(
        find.descendant(
          of: find.byKey(const Key('completion-bonus-amount')),
          matching: find.byType(TextField),
        ),
      );
    }

    expect(amountField().enabled, isTrue);
    await tester.enterText(
      find.byKey(const Key('completion-bonus-amount')),
      '20',
    );
    await tester.enterText(find.byKey(const Key('streak-bonus-max')), '7');
    await tester.pump();
    await tester.tap(find.byKey(const Key('completion-bonus-enabled')));
    await tester.pump();
    expect(amountField().enabled, isFalse);

    TextField streakMaxField() {
      return tester.widget<TextField>(
        find.descendant(
          of: find.byKey(const Key('streak-bonus-max')),
          matching: find.byType(TextField),
        ),
      );
    }

    expect(streakMaxField().enabled, isTrue);
    await tester.tap(find.byKey(const Key('streak-bonus-enabled')));
    await tester.pump();
    expect(streakMaxField().enabled, isFalse);
    await tester.tap(find.byKey(const Key('save-completion-bonus')));
    await tester.pumpAndSettle();
    expect(store.completionBonusEnabled, isFalse);
    expect(store.completionBonusPoints, 20);
    expect(store.streakBonusEnabled, isFalse);
    expect(store.streakBonusMaxPoints, 7);
    expect(find.text('Бонус збережено'), findsAtLeastNWidgets(1));
    expect(find.text(S.off), findsOneWidget);
  });

  testWidgets('parent settings can turn off the password', (tester) async {
    final store = testStore();
    await store.load();
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpParentSettings(tester, store);

    await openParentSetting(tester, const Key('settings-password'));
    expect(store.hasParentPassword, isTrue);
    expect(find.byKey(const Key('password-next')), findsOneWidget);

    await tester.tap(find.byKey(const Key('password-enabled')));
    await tester.pump();
    expect(find.byKey(const Key('password-next')), findsNothing);
    await tester.tap(find.byKey(const Key('save-password')));
    await tester.pumpAndSettle();
    expect(store.hasParentPassword, isFalse);
    expect(find.text('Пароль вимкнено'), findsAtLeastNWidgets(1));
    expect(find.text(S.off), findsOneWidget);
  });

  testWidgets('parent settings can set a password when none is on', (
    tester,
  ) async {
    final store = testStore(
      password: null,
      onboardingFlags: InMemoryOnboardingFlags(true),
    );
    await store.load();
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpParentSettings(tester, store);

    expect(find.text(S.off), findsOneWidget);
    await openParentSetting(tester, const Key('settings-password'));
    expect(find.byKey(const Key('password-next')), findsNothing);

    await tester.tap(find.byKey(const Key('password-enabled')));
    await tester.pump();
    expect(find.byKey(const Key('password-next')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('password-next')), 'mama');
    await tester.enterText(find.byKey(const Key('password-repeat')), 'mama');
    await tester.pump();
    await tester.tap(find.byKey(const Key('save-password')));
    await tester.pumpAndSettle();
    expect(store.hasParentPassword, isTrue);
    expect(store.checkPassword('mama'), isTrue);
    expect(find.text('Пароль змінено'), findsAtLeastNWidgets(1));
  });

  testWidgets('parent sheets close silently when nothing changed', (
    tester,
  ) async {
    final store = testStore(points: 20, strikes: 1);
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpParentSettings(tester, store);

    const sheets = [
      Key('settings-daily-tasks'),
      Key('settings-daily-optional-tasks'),
      Key('settings-goals'),
      Key('settings-bonus-points'),
      Key('completion-bonus-settings'),
      Key('day-highlight-settings'),
      Key('game-limit-settings'),
      Key('penalty-settings'),
      Key('settings-password'),
      Key('settings-backup'),
    ];
    for (final key in sheets) {
      await openParentSetting(tester, key);
      await tester.tap(find.byKey(const Key('settings-sheet-close')));
      await tester.pumpAndSettle();
      expect(find.text(S.unsavedSettingsTitle), findsNothing);
      expect(find.byKey(const Key('settings-sheet-close')), findsNothing);
    }
  });

  testWidgets('parent sheets ask before discarding unsaved changes', (
    tester,
  ) async {
    final store = testStore();
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpParentSettings(tester, store);

    Future<void> expectDiscardPrompt() async {
      await tester.tap(find.byKey(const Key('settings-sheet-close')));
      await tester.pumpAndSettle();
      expect(find.text(S.unsavedSettingsTitle), findsOneWidget);
      await tester.tap(find.text(S.cancel));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings-sheet-close')), findsOneWidget);
      await tester.tap(find.byKey(const Key('settings-sheet-close')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(S.close));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings-sheet-close')), findsNothing);
    }

    await openParentSetting(tester, const Key('game-limit-settings'));
    await tester.enterText(find.byKey(const Key('game-limit-rounds')), '3');
    await tester.pump();
    await expectDiscardPrompt();
    expect(store.rewardedPlays, AppConfig.rewardedPlays);

    await openParentSetting(tester, const Key('completion-bonus-settings'));
    await tester.tap(find.byKey(const Key('completion-bonus-enabled')));
    await tester.pump();
    await expectDiscardPrompt();
    expect(store.completionBonusEnabled, isTrue);

    await openParentSetting(tester, const Key('penalty-settings'));
    await tester.enterText(find.byKey(const Key('penalty-amount')), '15');
    await tester.pump();
    await expectDiscardPrompt();
    expect(store.penaltyPoints, AppConfig.defaultPenaltyPoints);

    await openParentSetting(tester, const Key('settings-password'));
    await tester.enterText(find.byType(TextField).first, '4826');
    await tester.pump();
    await expectDiscardPrompt();

    await openParentSetting(tester, const Key('settings-bonus-points'));
    await tester.enterText(find.byKey(const Key('bonus-amount')), '10');
    await tester.pump();
    await expectDiscardPrompt();
    expect(store.totalPoints, 0);
  });

  testWidgets('parent sheets save and close without a discard prompt', (
    tester,
  ) async {
    final store = testStore();
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpParentSettings(tester, store);

    await openParentSetting(tester, const Key('game-limit-settings'));
    await tester.enterText(find.byKey(const Key('game-limit-rounds')), '3');
    await tester.enterText(find.byKey(const Key('game-limit-rest')), '20');
    await tester.pump();
    await tester.tap(find.byKey(const Key('save-game-limit')));
    await tester.pumpAndSettle();
    expect(find.text(S.unsavedSettingsTitle), findsNothing);
    expect(find.byKey(const Key('game-limit-rounds')), findsNothing);
    expect(store.rewardedPlays, 3);
    expect(store.playLimitMinutes, 20);
  });

  testWidgets('home splits mandatory and optional tasks', (tester) async {
    final store = testStore(
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
        HabitTask(
          id: 'help',
          title: 'Допомогти вдома',
          points: 8,
          icon: 'star',
          optional: true,
        ),
      ],
    );
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    expect(find.text('Завдання на сьогодні'), findsOneWidget);
    expect(find.text('Застелити ліжко'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Додаткові завдання'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Додаткові завдання'), findsOneWidget);
    expect(find.text('Допомогти вдома'), findsOneWidget);
    expect(find.text(S.optionalTasksHint), findsNothing);
    expect(find.byKey(const Key('add-today-task')), findsOneWidget);
  });

  testWidgets('home explains extra tasks when the list is empty', (
    tester,
  ) async {
    final store = testStore(
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
      ],
    );
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text(S.optionalTasksHint),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Додаткові завдання'), findsOneWidget);
    expect(find.text(S.optionalTasksHint), findsOneWidget);
  });

  testWidgets('home can add a today-only task after parent approval', (
    tester,
  ) async {
    final store = testStore(
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
      ],
    );
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    await tester.scrollUntilVisible(
      find.byKey(const Key('add-today-task')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('add-today-task')));
    await tester.pump();

    expect(
      find.text('Введи пароль, щоб додати завдання на сьогодні'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField), 'nope');
    await tester.tap(find.text('Перевірити'));
    await tester.pump();
    expect(find.text('Неправильний пароль'), findsOneWidget);
    expect(find.text('Додати завдання'), findsNothing);

    await tester.enterText(find.byType(TextField), '4826');
    await tester.tap(find.text('Перевірити'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Додати завдання'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Прогулянка');
    await tester.tap(find.text('Зберегти'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Прогулянка'), findsOneWidget);
    expect(find.text('Додаткові завдання'), findsOneWidget);
    expect(store.tasks, hasLength(2));
    expect(store.tasks.last.title, 'Прогулянка');
    expect(store.tasks.last.todayOnly, isTrue);
    expect(store.tasks.last.optional, isTrue);
    expect(store.dailyTasks, hasLength(1));
    expect(store.extraTasks, hasLength(1));
  });

  testWidgets('home skips the parent gate when no password is set', (
    tester,
  ) async {
    final store = testStore(
      password: null,
      onboardingFlags: InMemoryOnboardingFlags(true),
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
      ],
    );
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    await tester.scrollUntilVisible(
      find.byKey(const Key('add-today-task')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('add-today-task')));
    await tester.pump();
    await tester.pump();

    expect(
      find.text('Введи пароль, щоб додати завдання на сьогодні'),
      findsNothing,
    );
    expect(find.text('Додати завдання'), findsOneWidget);
  });

  testWidgets('answer flash appears then fades away', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.cute,
        home: Builder(
          builder: (context) {
            return Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => showAnswerFlash(context),
                  child: const Text('go'),
                ),
              ),
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('go'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Молодець!'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('Молодець!')).style?.decoration,
      TextDecoration.none,
    );

    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(find.text('Молодець!'), findsNothing);
  });

  testWidgets('answer flash sits above the keyboard', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.cute,
        home: Builder(
          builder: (context) {
            return Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => showAnswerFlash(context),
                  child: const Text('go'),
                ),
              ),
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('go'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final center = tester.getCenter(find.text('Молодець!'));
    expect(center.dy, lessThan(320));

    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
  });

  testWidgets('mascot keeps the same size for every mood', (tester) async {
    Future<Size> sizeFor(AxolotlMood mood) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: AxolotlMascot(mood: mood, size: 128, animate: false),
          ),
        ),
      );
      await tester.pump();
      return tester.getSize(find.byType(AxolotlMascot));
    }

    const slot = Size(128, 128);
    expect(await sizeFor(AxolotlMood.happy), slot);
    expect(await sizeFor(AxolotlMood.cheer), slot);
    expect(await sizeFor(AxolotlMood.celebrate), slot);
  });

  testWidgets('game field keeps focus after the keyboard opens', (
    tester,
  ) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.cute,
        home: GameScaffold(
          title: 'Гра',
          mood: AxolotlMood.happy,
          child: GameInputBody(
            chrome: const [Text('Раунди')],
            prompt: const [Text('Підказка')],
            field: TextField(focusNode: focus),
            action: FilledButton(
              onPressed: () {},
              child: const Text('Перевірити'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(focus.hasFocus, isTrue);
    expect(find.text('Раунди'), findsOneWidget);

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(focus.hasFocus, isTrue);
    expect(find.text('Раунди'), findsOneWidget);
  });

  test('timer counts up, pauses, and records history', () async {
    var clock = DateTime(2026, 9, 5, 12);
    final store = testStore(now: () => clock);
    await store.load();

    await store.startTimer(
      duration: const Duration(minutes: 5),
      reason: 'Читання',
    );
    clock = clock.add(const Duration(seconds: 12));
    expect(store.timerElapsed, const Duration(seconds: 12));

    await store.pauseTimer();
    clock = clock.add(const Duration(seconds: 30));
    expect(store.timerElapsed, const Duration(seconds: 12));

    await store.resumeTimer();
    clock = clock.add(const Duration(seconds: 8));
    expect(store.timerElapsed, const Duration(seconds: 20));

    await store.abandonTimer();
    expect(store.activeTimer, isNull);
    expect(store.timerHistory, hasLength(1));
    expect(store.timerHistory.single.reason, 'Читання');
    expect(store.timerHistory.single.status, TimerStatus.abandoned);
    expect(store.timerHistory.single.elapsedMillis, 20000);
  });

  test('timer completes only after the target time', () async {
    var clock = DateTime(2026, 9, 5, 12);
    final store = testStore(now: () => clock);
    await store.load();

    await store.startTimer(duration: const Duration(minutes: 1));
    clock = clock.add(const Duration(seconds: 10));
    await store.completeTimer();
    expect(store.activeTimer, isNotNull);
    expect(store.timerHistory, isEmpty);

    clock = clock.add(const Duration(seconds: 50));
    await store.completeTimer();
    expect(store.activeTimer, isNull);
    expect(store.timerHistory.single.status, TimerStatus.completed);
    expect(store.timerHistory.single.elapsedMillis, 60000);
  });

  test('reloading finishes a timer that already ran out', () async {
    var clock = DateTime(2026, 9, 5, 12);
    final repo = InMemoryTimerRepository();
    final store = testStore(now: () => clock, timerRepo: repo);
    await store.load();
    await store.startTimer(duration: const Duration(minutes: 1), reason: 'Сон');
    clock = clock.add(const Duration(minutes: 2));

    final again = testStore(now: () => clock, timerRepo: repo);
    await again.load();
    expect(again.activeTimer, isNull);
    expect(again.timerHistory.single.reason, 'Сон');
    expect(again.timerHistory.single.status, TimerStatus.completed);
  });

  test('backup exports and imports timer history', () async {
    var clock = DateTime(2026, 9, 5, 12);
    final source = testStore(now: () => clock);
    await source.load();
    await source.startTimer(
      duration: const Duration(minutes: 5),
      reason: 'Читання',
    );
    clock = clock.add(const Duration(minutes: 5));
    await source.completeTimer();
    await source.setTimerEnabled(false);

    final snapshot = source.exportBackup();
    expect(snapshot.toJson()['data']['timer'], isA<Map<String, dynamic>>());
    expect(snapshot.timer.enabled, isFalse);
    expect(snapshot.timer.history, hasLength(1));
    expect(snapshot.timer.history.single.reason, 'Читання');
    expect(snapshot.timer.history.single.status, TimerStatus.completed);

    final target = testStore(
      timerHistory: [
        TimerSession(
          id: 'old',
          targetMillis: 1000,
          startedAt: clock.toIso8601String(),
          reason: 'Старе',
          status: TimerStatus.abandoned,
        ),
      ],
    );
    await target.load();
    await target.importBackup(snapshot);
    expect(target.timerEnabled, isFalse);
    expect(target.timerHistory.single.reason, 'Читання');
    expect(target.timerHistory.single.status, TimerStatus.completed);
  });

  test('old backups without timer data still import', () {
    final restored = BackupSnapshot.fromJson({
      'app': 'axo',
      'format': 2,
      'exportedAt': '2026-08-29T00:00:00.000Z',
      'data': {
        'points': 0,
        'onboardingComplete': true,
        'tasks': {'day': '2026-08-29', 'tasks': <Map<String, dynamic>>[]},
        'goals': <Map<String, dynamic>>[],
        'history': <String, dynamic>{},
        'gamePlays': {'day': '2026-08-29', 'counts': <String, dynamic>{}},
      },
    });
    expect(restored.timer.enabled, AppConfig.defaultTimerEnabled);
    expect(restored.timer.musicMuted, AppConfig.defaultTimerMusicMuted);
    expect(restored.timer.history, isEmpty);
    expect(restored.timer.active, isNull);
  });

  test('clock drag maps around the face to minutes', () {
    expect(TimerClock.minutesForOffset(const Offset(100, 20), size: 200), 60);
    expect(TimerClock.minutesForOffset(const Offset(180, 100), size: 200), 15);
    expect(TimerClock.minutesForOffset(const Offset(100, 180), size: 200), 30);
    expect(TimerClock.minutesForOffset(const Offset(20, 100), size: 200), 45);
  });

  test('Ukrainian timer records pluralization', () {
    expect(S.recordsWord(1), '1 запис');
    expect(S.recordsWord(2), '2 записи');
    expect(S.recordsWord(5), '5 записів');
    expect(S.recordsWord(21), '21 запис');
  });

  testWidgets('home fab starts a timer that counts up', (tester) async {
    var clock = DateTime(2026, 9, 5, 12);
    final store = testStore(now: () => clock);
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    expect(find.byKey(const Key('timer-fab')), findsOneWidget);
    await tester.tap(find.byKey(const Key('timer-fab')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('timer-start')), findsOneWidget);

    await tester.tap(find.byKey(const Key('timer-preset-1')));
    await tester.enterText(find.byKey(const Key('timer-reason')), 'Читання');
    await tester.tap(find.byKey(const Key('timer-start')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byKey(const Key('timer-run-clock')), findsOneWidget);
    expect(find.byKey(const Key('timer-mute')), findsOneWidget);
    expect(find.text('Читання'), findsWidgets);
    expect(store.activeTimer, isNotNull);

    clock = clock.add(const Duration(seconds: 12));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('0:12'), findsWidgets);

    await tester.tap(find.byKey(const Key('timer-pause')));
    await tester.pump();
    clock = clock.add(const Duration(seconds: 20));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('0:12'), findsWidgets);
    expect(find.byKey(const Key('timer-resume')), findsOneWidget);

    await tester.tap(find.byKey(const Key('timer-resume')));
    await tester.pump();
    clock = clock.add(const Duration(seconds: 48));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const Key('timer-done')), findsOneWidget);
    expect(store.timerHistory.single.status, TimerStatus.completed);
    expect(store.timerHistory.single.reason, 'Читання');

    await tester.tap(find.byKey(const Key('timer-done')));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('timer-fab')), findsOneWidget);
  });

  testWidgets('abandoning the timer stores it in history', (tester) async {
    var clock = DateTime(2026, 9, 5, 12);
    final store = testStore(now: () => clock);
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();
    await tester.tap(find.byKey(const Key('timer-fab')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const Key('timer-start')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    clock = clock.add(const Duration(seconds: 9));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.byKey(const Key('timer-abandon')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('timer-abandon-confirm')));
    await tester.pump();
    await tester.pump();

    expect(store.activeTimer, isNull);
    expect(store.timerHistory.single.status, TimerStatus.abandoned);
    expect(store.timerHistory.single.elapsedMillis, 9000);
    expect(find.byKey(const Key('timer-fab')), findsOneWidget);
  });

  testWidgets('parent settings show timer history and can hide the fab', (
    tester,
  ) async {
    var clock = DateTime(2026, 9, 5, 12, 30);
    final store = testStore(
      now: () => clock,
      timerHistory: [
        TimerSession(
          id: '1',
          reason: 'Читання',
          targetMillis: const Duration(minutes: 5).inMilliseconds,
          elapsedMillis: const Duration(minutes: 5).inMilliseconds,
          startedAt: clock.toIso8601String(),
          endedAt: clock.toIso8601String(),
          status: TimerStatus.completed,
        ),
      ],
    );
    await store.load();
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpParentSettings(tester, store);
    await openParentSetting(tester, const Key('settings-timer'));
    expect(find.text('Читання'), findsOneWidget);
    expect(find.text(S.timerCompleted), findsOneWidget);

    await tester.tap(find.byKey(const Key('timer-enabled')));
    await tester.pump();
    expect(store.timerEnabled, isFalse);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();
    expect(find.byKey(const Key('timer-fab')), findsNothing);
  });

  test('timer music mute is remembered after a reload', () async {
    final repo = InMemoryTimerRepository();
    final store = testStore(timerRepo: repo);
    await store.load();
    expect(store.timerMusicMuted, isFalse);

    await store.setTimerMusicMuted(true);
    expect(store.timerMusicMuted, isTrue);

    final again = testStore(timerRepo: repo);
    await again.load();
    expect(again.timerMusicMuted, isTrue);
  });

  test('backup round-trips timer music mute', () async {
    final source = testStore();
    await source.load();
    await source.setTimerMusicMuted(true);

    final target = testStore();
    await target.load();
    await target.importBackup(source.exportBackup());
    expect(target.timerMusicMuted, isTrue);
  });

  testWidgets('timer mute stays off for the next round', (tester) async {
    final repo = InMemoryTimerRepository();
    final store = testStore(timerRepo: repo);
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await store.startTimer(duration: const Duration(minutes: 5));
    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(theme: AppTheme.cute, home: const TimerRunOverlay()),
      ),
    );
    await tester.pump();

    expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);
    await tester.tap(find.byKey(const Key('timer-mute')));
    await tester.pump();
    expect(store.timerMusicMuted, isTrue);
    expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);

    await store.abandonTimer();
    await store.startTimer(duration: const Duration(minutes: 5));
    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(theme: AppTheme.cute, home: const TimerRunOverlay()),
      ),
    );
    await tester.pump();
    expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);
    expect(store.timerMusicMuted, isTrue);
  });

  testWidgets('muted timer still plays the done sound screen', (tester) async {
    var clock = DateTime(2026, 9, 5, 12);
    final store = testStore(now: () => clock, timerMusicMuted: true);
    await store.load();
    await store.startTimer(duration: const Duration(minutes: 1));
    await tester.pumpWidget(
      HabitScope(
        store: store,
        child: MaterialApp(theme: AppTheme.cute, home: const TimerRunOverlay()),
      ),
    );
    await tester.pump();
    expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);

    clock = clock.add(const Duration(minutes: 1));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const Key('timer-done')), findsOneWidget);
    expect(store.timerHistory.single.status, TimerStatus.completed);
  });

  test('evening leftover reminder is scheduled only for required tasks', () {
    final now = DateTime(2026, 9, 12, 20);
    expect(
      nextEveningAt(
        now: now,
        hour: 21,
        minute: 0,
        enabled: true,
        hasLeftovers: true,
      ),
      DateTime(2026, 9, 12, 21),
    );
    expect(
      nextEveningAt(
        now: DateTime(2026, 9, 12, 21),
        hour: 21,
        minute: 0,
        enabled: true,
        hasLeftovers: true,
      ),
      DateTime(2026, 9, 13, 21),
    );
    expect(
      nextEveningAt(
        now: now,
        hour: 21,
        minute: 0,
        enabled: false,
        hasLeftovers: true,
      ),
      isNull,
    );
    expect(
      nextEveningAt(
        now: now,
        hour: 21,
        minute: 0,
        enabled: true,
        hasLeftovers: false,
      ),
      isNull,
    );
  });

  test(
    'evening reminder tracks pending and submitted required tasks',
    () async {
      final reminders = InMemoryReminderScheduler();
      var clock = DateTime(2026, 9, 12, 20);
      final store = testStore(
        now: () => clock,
        reminders: reminders,
        tasks: const [
          HabitTask(id: 'bed', title: 'Ліжко', points: 10, icon: 'bed'),
          HabitTask(
            id: 'help',
            title: 'Допомогти',
            points: 5,
            icon: 'star',
            optional: true,
          ),
        ],
      );
      await store.load();
      expect(
        reminders.scheduled[ReminderId.eveningLeftovers]?.when,
        DateTime(2026, 9, 12, 21),
      );

      await store.submit('bed');
      expect(
        reminders.scheduled.containsKey(ReminderId.eveningLeftovers),
        isTrue,
      );

      await store.verify('bed');
      expect(
        reminders.scheduled.containsKey(ReminderId.eveningLeftovers),
        isFalse,
      );
    },
  );

  test('optional leftovers do not schedule the evening reminder', () async {
    final reminders = InMemoryReminderScheduler();
    final store = testStore(
      now: () => DateTime(2026, 9, 12, 20),
      reminders: reminders,
      tasks: const [
        HabitTask(
          id: 'help',
          title: 'Допомогти',
          points: 5,
          icon: 'star',
          optional: true,
        ),
      ],
    );
    await store.load();
    expect(
      reminders.scheduled.containsKey(ReminderId.eveningLeftovers),
      isFalse,
    );
  });

  test(
    'timer reminder is scheduled while running and cancelled otherwise',
    () async {
      final reminders = InMemoryReminderScheduler();
      var clock = DateTime(2026, 9, 12, 12);
      final store = testStore(now: () => clock, reminders: reminders);
      await store.load();

      await store.startTimer(
        duration: const Duration(minutes: 5),
        reason: 'Читання',
      );
      expect(reminders.requestCount, 1);
      expect(reminders.serviceStarts, 1);
      expect(reminders.shown.single.id, ReminderId.timer);
      expect(reminders.shown.single.title, S.timer);
      expect(reminders.shown.single.body, 'Читання');
      expect(reminders.shown.single.actionLabel, S.timerMute);
      expect(
        reminders.scheduled[ReminderId.timer]?.when,
        DateTime(2026, 9, 12, 12, 5, 3),
      );
      expect(reminders.scheduled[ReminderId.timer]?.title, S.timerDone);

      clock = clock.add(const Duration(seconds: 12));
      await store.pauseTimer();
      expect(reminders.serviceStops, 1);
      expect(reminders.scheduled.containsKey(ReminderId.timer), isFalse);

      clock = clock.add(const Duration(seconds: 30));
      await store.resumeTimer();
      expect(reminders.serviceStarts, 2);
      expect(reminders.shown, hasLength(2));
      expect(
        reminders.scheduled[ReminderId.timer]?.when,
        DateTime(2026, 9, 12, 12, 5, 33),
      );

      await store.abandonTimer();
      expect(reminders.serviceStops, 2);
      expect(reminders.scheduled.containsKey(ReminderId.timer), isFalse);
    },
  );

  test('timer without a reason uses the default ongoing text', () async {
    final reminders = InMemoryReminderScheduler();
    final store = testStore(
      now: () => DateTime(2026, 9, 12, 12),
      reminders: reminders,
    );
    await store.load();
    await store.startTimer(duration: const Duration(minutes: 2));
    expect(reminders.shown.single.body, 'Йде таймер');
  });

  test(
    'notification mute action toggles timer music and updates the label',
    () async {
      final reminders = InMemoryReminderScheduler();
      final store = testStore(
        now: () => DateTime(2026, 9, 12, 12),
        reminders: reminders,
      );
      await store.load();
      await store.startTimer(duration: const Duration(minutes: 5));
      expect(store.timerMusicMuted, isFalse);

      await reminders.fire(timerMuteAction);
      expect(store.timerMusicMuted, isTrue);
      expect(reminders.shown.last.actionLabel, S.timerUnmute);
      expect(reminders.serviceStarts, 1);

      await reminders.fire(timerMuteAction);
      expect(store.timerMusicMuted, isFalse);
      expect(reminders.shown.last.actionLabel, S.timerMute);
    },
  );

  test('completing the timer cancels its notification', () async {
    final reminders = InMemoryReminderScheduler();
    var clock = DateTime(2026, 9, 12, 12);
    final store = testStore(now: () => clock, reminders: reminders);
    await store.load();
    await store.startTimer(duration: const Duration(minutes: 1));
    clock = clock.add(const Duration(minutes: 1));
    await store.completeTimer();
    expect(reminders.serviceStops, 1);
    expect(reminders.scheduled.containsKey(ReminderId.timer), isFalse);
  });

  test('denied notification permission skips scheduling', () async {
    final reminders = InMemoryReminderScheduler(permissionGranted: false);
    final store = testStore(
      now: () => DateTime(2026, 9, 12, 20),
      reminders: reminders,
      tasks: const [
        HabitTask(id: 'bed', title: 'Ліжко', points: 10, icon: 'bed'),
      ],
    );
    await store.load();
    await store.startTimer(duration: const Duration(minutes: 5));
    expect(reminders.scheduled, isEmpty);
  });

  test('backup round-trips evening reminder settings', () async {
    final source = testStore(
      eveningReminderEnabled: false,
      eveningReminderHour: 20,
      eveningReminderMinute: 30,
    );
    await source.load();
    final snapshot = source.exportBackup();
    expect(snapshot.eveningReminderEnabled, isFalse);
    expect(snapshot.eveningReminderHour, 20);
    expect(snapshot.eveningReminderMinute, 30);

    final restored = BackupSnapshot.fromJson(
      jsonDecode(snapshot.encode()) as Map<String, dynamic>,
    );
    expect(restored.eveningReminderEnabled, isFalse);
    expect(restored.eveningReminderHour, 20);
    expect(restored.eveningReminderMinute, 30);

    final old = BackupSnapshot.fromJson({
      'app': 'axo',
      'format': 1,
      'exportedAt': '2026-08-29T00:00:00.000Z',
      'data': {
        'points': 10,
        'onboardingComplete': true,
        'tasks': TaskSnapshot(day: todayStamp(), tasks: const []).toJson(),
        'goals': <dynamic>[],
        'history': const DayHistory().toJson(),
        'gamePlays': GamePlaysSnapshot.empty().toJson(),
      },
    });
    expect(old.eveningReminderEnabled, AppConfig.defaultEveningReminderEnabled);
    expect(old.eveningReminderHour, AppConfig.defaultEveningReminderHour);
    expect(old.eveningReminderMinute, AppConfig.defaultEveningReminderMinute);

    final target = testStore();
    await target.load();
    await target.importBackup(snapshot);
    expect(target.eveningReminderEnabled, isFalse);
    expect(target.eveningReminderHour, 20);
    expect(target.eveningReminderMinute, 30);
  });

  testWidgets('parent settings can toggle the evening reminder', (
    tester,
  ) async {
    final store = testStore();
    await store.load();
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpParentSettings(tester, store);
    await openParentSetting(tester, const Key('settings-reminders'));
    expect(find.text(S.eveningReminder), findsWidgets);
    expect(store.eveningReminderEnabled, isTrue);

    await tester.tap(find.byKey(const Key('evening-reminder-enabled')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('save-reminders')));
    await tester.pumpAndSettle();
    expect(store.eveningReminderEnabled, isFalse);
    expect(find.text(S.off), findsOneWidget);
  });

  testWidgets('parent settings can switch to English', (tester) async {
    final store = testStore();
    await store.load();
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => S.language = AppLanguage.uk);

    await pumpParentSettings(tester, store);
    expect(find.text('Мова'), findsOneWidget);
    expect(find.text('Українська'), findsOneWidget);

    await openParentSetting(tester, const Key('settings-language'));
    expect(find.text(S.languageHint), findsOneWidget);
    await tester.tap(find.byKey(const Key('language-en')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('save-language')));
    await tester.pumpAndSettle();

    expect(store.language, AppLanguage.en);
    expect(store.languageChosen, isTrue);
    expect(find.text('Language saved'), findsOneWidget);
    expect(find.text('Parent section'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
  });

  testWidgets('parent settings can turn off the day highlight prompt', (
    tester,
  ) async {
    final store = testStore();
    await store.load();
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpParentSettings(tester, store);
    await openParentSetting(tester, const Key('day-highlight-settings'));
    expect(find.text(S.dayHighlightHeading), findsWidgets);
    expect(store.dayHighlightEnabled, isTrue);

    await tester.tap(find.byKey(const Key('day-highlight-enabled')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('save-day-highlight')));
    await tester.pumpAndSettle();
    expect(store.dayHighlightEnabled, isFalse);
    expect(find.text(S.dayHighlightSaved), findsAtLeastNWidgets(1));
    expect(find.text(S.off), findsOneWidget);
  });

  test('import backup rolls back when a write fails', () async {
    final source = testStore(
      points: 40,
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
      ],
    );
    await source.load();
    final snapshot = source.exportBackup();

    final pointsRepo = InMemoryPointsRepository(1);
    final day = todayStamp();
    final taskRepo = InMemoryTaskRepository(
      TaskSnapshot(
        day: day,
        tasks: const [
          HabitTask(id: 'other', title: 'Інше', points: 5, icon: 'star'),
        ],
      ),
    );
    final target = HabitStore(
      pointsRepo: pointsRepo,
      taskRepo: taskRepo,
      parentAuth: InMemoryParentAuth('keep-me'),
      gamePlays: InMemoryGamePlaysRepository(),
      goalRepo: _FailingGoalRepository(InMemoryGoalRepository()),
      historyRepo: InMemoryDayHistoryRepository(),
      celebrateFor: Duration.zero,
    );
    await target.load();
    expect(target.totalPoints, 1);
    expect(target.tasks.single.id, 'other');

    await expectLater(target.importBackup(snapshot), throwsStateError);

    expect(target.totalPoints, 1);
    expect(target.tasks.single.id, 'other');
    expect(await pointsRepo.fetchTotal(), 1);
    expect((await taskRepo.loadToday()).current.tasks.single.id, 'other');
  });

  testWidgets('import result dialog shows a single ok button', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.cute,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              key: const Key('show-result'),
              onPressed: () => showImportResultDialog(
                context,
                title: S.importSuccessTitle,
                body: S.importSuccessBody,
              ),
              child: const Text('show'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('show-result')));
    await tester.pumpAndSettle();

    expect(find.text(S.importSuccessTitle), findsOneWidget);
    expect(find.text(S.importSuccessBody), findsOneWidget);
    expect(find.byKey(const Key('import-result-ok')), findsOneWidget);
    expect(find.text(S.ok), findsOneWidget);

    await tester.tap(find.byKey(const Key('import-result-ok')));
    await tester.pumpAndSettle();
    expect(find.text(S.importSuccessTitle), findsNothing);
  });

  testWidgets('import error dialog shows the error copy', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.cute,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              key: const Key('show-error'),
              onPressed: () => showImportResultDialog(
                context,
                title: S.importErrorTitle,
                body: S.importErrorBody,
              ),
              child: const Text('show'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('show-error')));
    await tester.pumpAndSettle();

    expect(find.text(S.importErrorTitle), findsOneWidget);
    expect(find.text(S.importErrorBody), findsOneWidget);
    expect(find.byKey(const Key('import-result-ok')), findsOneWidget);

    await tester.tap(find.byKey(const Key('import-result-ok')));
    await tester.pumpAndSettle();
    expect(find.text(S.importErrorTitle), findsNothing);
  });

  test('axo wakes up, warms to tasks, and celebrates a full day', () async {
    const tasks = [
      HabitTask(id: 't1', title: 'Brush teeth', points: 5, icon: 'star'),
      HabitTask(id: 't2', title: 'Read', points: 5, icon: 'book'),
    ];
    final store = testStore(tasks: tasks);
    await store.load();

    expect(store.axoMood, AxolotlMood.sleepy);
    await store.submit('t1');
    expect(store.axoMood, AxolotlMood.encouraging);
    expect(store.axo.energy, greaterThan(AppConfig.axoMorningEnergy));

    await store.verify('t1');
    expect(store.axoMood, AxolotlMood.encouraging);

    await store.submit('t2');
    await store.verify('t2');
    expect(store.axoMood, AxolotlMood.celebrate);
    expect(store.axo.tally.allDone, isTrue);
    expect(store.axo.bond, greaterThan(20));
  });

  test('axo misses the child after two quiet days', () async {
    final now = DateTime.now();
    final twoDaysAgo = stampFromDate(
      DateTime(now.year, now.month, now.day - 2),
    );
    final store = testStore(
      tasks: const [
        HabitTask(id: 't1', title: 'Brush teeth', points: 5, icon: 'star'),
      ],
      axoRepo: InMemoryAxoRepository(AxoState(lastActiveDay: twoDaysAgo)),
    );
    await store.load();

    expect(store.axoMood, AxolotlMood.misses);
  });

  test(
    'proud nudge is scheduled only while the app is in background',
    () async {
      final reminders = InMemoryReminderScheduler();
      final store = testStore(
        tasks: const [
          HabitTask(id: 't1', title: 'Brush teeth', points: 5, icon: 'star'),
        ],
        reminders: reminders,
      );
      await store.load();
      await store.submit('t1');
      await store.verify('t1');
      await store.setAppForeground(false);

      expect(reminders.scheduled.containsKey(ReminderId.moodProud), isTrue);

      await store.setAppForeground(true);
      expect(reminders.scheduled.containsKey(ReminderId.moodProud), isFalse);
    },
  );

  test('misses nudge is scheduled after two quiet days', () async {
    final now = DateTime.now();
    final twoDaysAgo = stampFromDate(
      DateTime(now.year, now.month, now.day - 2),
    );
    final reminders = InMemoryReminderScheduler();
    final store = testStore(
      tasks: const [
        HabitTask(id: 't1', title: 'Brush teeth', points: 5, icon: 'star'),
      ],
      reminders: reminders,
      axoRepo: InMemoryAxoRepository(AxoState(lastActiveDay: twoDaysAgo)),
    );
    await store.load();

    expect(reminders.scheduled.containsKey(ReminderId.moodMisses), isTrue);
  });

  test('axo state rides along in the backup', () async {
    final store = testStore(
      tasks: const [
        HabitTask(id: 't1', title: 'Brush teeth', points: 5, icon: 'star'),
      ],
    );
    await store.load();
    await store.submit('t1');

    final json = store.exportBackup().toJson();
    expect(json['data']['axo'], isA<Map<String, dynamic>>());
    final restored = BackupSnapshot.fromJson(json);
    expect(restored.axo.bond, store.axo.bond);
  });

  test('best streak remembers the longest run of full days', () {
    const history = DayHistory(
      days: {
        '2026-08-01': DayProgress(day: '2026-08-01', completed: 1, total: 1),
        '2026-08-02': DayProgress(day: '2026-08-02', completed: 2, total: 2),
        '2026-08-03': DayProgress(day: '2026-08-03', completed: 1, total: 1),
        '2026-08-05': DayProgress(day: '2026-08-05', completed: 1, total: 1),
        '2026-08-06': DayProgress(day: '2026-08-06', completed: 0, total: 2),
      },
    );

    expect(history.bestStreak, 3);
    expect(history.currentStreak('2026-08-05'), 1);
  });

  test('games played are counted for badges and survive a reload', () async {
    final repo = InMemoryAchievementsRepository();
    final store = testStore(achievementsRepo: repo);
    await store.load();
    await store.tryAwardGamePlay('memory');
    await store.tryAwardGamePlay('memory');

    expect(store.badgeStats.games, 2);

    final reloaded = testStore(achievementsRepo: repo);
    await reloaded.load();
    expect(reloaded.badgeStats.games, 2);
  });

  test('badge kinds are ordered by tiers, then by progress', () {
    const stats = BadgeStats(tasks: 120, bestStreak: 3);
    final kinds = badgeKindsByAchievement(stats);

    expect(kinds.length, BadgeKind.values.length);
    expect(kinds.first, BadgeKind.tasks);
    expect(kinds[1], BadgeKind.streak);
    expect(kinds.toSet().length, BadgeKind.values.length);
  });

  test('good streak, active days and perfect weekends come from history', () {
    const history = DayHistory(
      days: {
        '2026-08-01': DayProgress(day: '2026-08-01', completed: 1, total: 1),
        '2026-08-02': DayProgress(day: '2026-08-02', completed: 1, total: 1),
        '2026-08-08': DayProgress(day: '2026-08-08', completed: 1, total: 1),
        '2026-08-09': DayProgress(day: '2026-08-09', completed: 1, total: 1),
        '2026-08-10': DayProgress(day: '2026-08-10', completed: 0, total: 2),
      },
      highlights: {'2026-08-03': 'a', '2026-08-04': 'b', '2026-08-06': 'c'},
    );

    expect(history.goodStreak, 2);
    expect(history.perfectWeekends, 2);
    expect(history.activeDays, 4);
  });

  test('points and timer minutes feed the badge counters', () async {
    final repo = InMemoryAchievementsRepository();
    final store = testStore(achievementsRepo: repo);
    await store.load();

    await store.tryAwardGamePlay('memory');

    expect(store.badgeStats.games, 1);
    expect(store.badgeStats.points, AppConfig.gamePlayPoints);
  });

  test('badges are announced once', () async {
    final repo = InMemoryAchievementsRepository();
    final store = testStore(
      achievementsRepo: repo,
      history: const DayHistory(
        days: {
          '2026-08-25': DayProgress(day: '2026-08-25', completed: 5, total: 5),
          '2026-08-26': DayProgress(day: '2026-08-26', completed: 5, total: 5),
        },
      ),
    );
    await store.load();

    expect(store.badgeStats.tasks, 10);
    expect(store.isBadgeEarned(badgesOf(BadgeKind.tasks).first), isTrue);

    final first = await store.awardNewBadges();
    expect(first.map((badge) => badge.id), contains('tasks:10'));
    expect(store.badgeEarnedOn('tasks:10'), todayStamp());

    final second = await store.awardNewBadges();
    expect(second, isEmpty);
    expect(repo.achievements.earnedOn('tasks:10'), todayStamp());
  });

  testWidgets('a good thing can be written before the tasks are done', (
    tester,
  ) async {
    final store = testStore(
      tasks: const [
        HabitTask(id: 'bed', title: 'Застелити ліжко', points: 10, icon: 'bed'),
      ],
    );
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    expect(store.pendingCount, 1);
    await tester.scrollUntilVisible(
      find.byKey(const Key('good-thing-button')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('good-thing-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('day-highlight-dialog')), findsOneWidget);
    expect(find.text(S.dayHighlightToday), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('day-highlight-field')),
      'Побачив веселку',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('day-highlight-save')));
    await tester.pump();
    await tester.pump();

    expect(store.highlightOn(todayStamp()), 'Побачив веселку');
    expect(find.byKey(const Key('badge-award-dialog')), findsOneWidget);
    expect(find.byKey(const Key('awarded-goodThings:1')), findsOneWidget);

    await tester.tap(find.byKey(const Key('badge-award-ok')));
    await tester.pump();

    expect(store.badgeEarnedOn('goodThings:1'), todayStamp());
    expect(find.byKey(const Key('badge-award-dialog')), findsNothing);
  });

  testWidgets('saving the good thing again edits the note', (tester) async {
    final store = testStore(
      history: const DayHistory(highlights: {'2026-08-27': 'Старий запис'}),
      now: () => DateTime(2026, 8, 27),
    );
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    await tester.scrollUntilVisible(
      find.byKey(const Key('good-thing-button')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('good-thing-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller?.text, 'Старий запис');
    expect(find.text(S.cancel), findsOneWidget);
  });

  testWidgets('good things log lists notes newest first', (tester) async {
    final store = testStore(
      history: const DayHistory(
        activatedOn: '2026-08-20',
        highlights: {
          '2026-08-25': 'Стара радість',
          '2026-08-26': 'Нова радість',
        },
      ),
      now: () => DateTime(2026, 8, 27),
    );
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    await tester.scrollUntilVisible(
      find.byKey(const Key('good-things-card')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('good-things-card')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(
      find.descendant(
        of: find.byKey(const Key('good-thing-2026-08-26')),
        matching: find.text('Нова радість'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('good-thing-2026-08-25')),
        matching: find.text('Стара радість'),
      ),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(find.byKey(const Key('good-thing-2026-08-26'))).dy,
      lessThan(
        tester.getTopLeft(find.byKey(const Key('good-thing-2026-08-25'))).dy,
      ),
    );
    expect(find.byKey(const Key('good-things-add')), findsOneWidget);
  });

  testWidgets('badge row shows every category, most achieved first', (
    tester,
  ) async {
    final store = testStore(
      history: const DayHistory(
        activatedOn: '2026-08-20',
        days: {
          '2026-08-25': DayProgress(day: '2026-08-25', completed: 5, total: 5),
          '2026-08-26': DayProgress(day: '2026-08-26', completed: 5, total: 5),
        },
      ),
      now: () => DateTime(2026, 8, 27),
    );
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    await tester.scrollUntilVisible(
      find.byKey(const Key('badge-row')),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();

    const tasksKey = Key('badge-tasks:10');
    const streakKey = Key('badge-streak:5');

    expect(find.byKey(tasksKey), findsOneWidget);
    expect(find.byKey(streakKey), findsOneWidget);
    expect(find.byKey(const Key('badge-goodThings:1')), findsOneWidget);
    expect(find.byKey(const Key('badge-games:10')), findsOneWidget);
    expect(find.byKey(const Key('badge-perfectDays:10')), findsOneWidget);
    expect(find.byKey(const Key('badge-points:100')), findsOneWidget);
    expect(find.byKey(const Key('badge-goals:1')), findsOneWidget);
    expect(find.byKey(const Key('badge-activeDays:10')), findsOneWidget);
    expect(find.byKey(const Key('badge-timerMinutes:30')), findsOneWidget);
    expect(find.byKey(const Key('badge-goodStreak:3')), findsOneWidget);
    expect(find.byKey(const Key('badge-perfectWeekends:1')), findsOneWidget);
    expect(find.byKey(const Key('badge-daysWithAxo:7')), findsOneWidget);

    expect(tester.widget<BadgeMedallion>(find.byKey(tasksKey)).earned, isTrue);
    expect(
      tester.widget<BadgeMedallion>(find.byKey(streakKey)).earned,
      isFalse,
    );

    // Ten tasks already earn tier 1, so tasks lead the row.
    expect(
      tester.getCenter(find.byKey(tasksKey)).dx,
      lessThan(tester.getCenter(find.byKey(streakKey)).dx),
    );

    await tester.tap(find.byKey(tasksKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('badge-dialog-tasks:10')), findsOneWidget);
    expect(find.text(S.badgeTierName(1)), findsOneWidget);
    expect(find.text(S.badgeRequirement(BadgeKind.tasks, 10)), findsOneWidget);
  });

  testWidgets('all badges screen lists every category and tier', (
    tester,
  ) async {
    final store = testStore(
      history: const DayHistory(
        activatedOn: '2026-08-20',
        highlights: {'2026-08-26': 'Веселка'},
      ),
      now: () => DateTime(2026, 8, 27),
    );
    await store.load();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    await tester.scrollUntilVisible(
      find.byKey(const Key('all-badges')),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('all-badges')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byKey(const Key('badge-kind-goodThings')), findsOneWidget);
    expect(find.byKey(const Key('badge-all-goodThings:250')), findsOneWidget);
    expect(find.byKey(const Key('badge-all-tasks:10000')), findsOneWidget);
    expect(
      tester
          .widget<BadgeMedallion>(
            find.byKey(const Key('badge-all-goodThings:1')),
          )
          .earned,
      isTrue,
    );
  });
  testWidgets('parent settings links a phone to the parent app', (
    tester,
  ) async {
    final store = testStore();
    await store.load();
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpParentSettings(tester, store);

    await openParentSetting(tester, const Key('settings-parent-link'));

    expect(find.byKey(const Key('sync-code-field')), findsOneWidget);
    expect(find.byKey(const Key('sync-connect')), findsOneWidget);
    expect(find.byKey(const Key('sync-send')), findsNothing);
  });

  testWidgets('typing only the code links the phone to the default server', (
    tester,
  ) async {
    final claims = <Map<String, dynamic>>[];
    final client = MockClient((request) async {
      const json = {'content-type': 'application/json; charset=utf-8'};
      switch (request.url.path) {
        case '/api/axo/link/claim':
          claims.add(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response(
            jsonEncode({
              'deviceId': 'dev1',
              'deviceName': 'Axo',
              'token': 'axo_test',
              'server': request.url.origin,
            }),
            200,
            headers: json,
          );
        case '/api/axo/upload':
          return http.Response(
            '{"days":1,"tasks":0,"statuses":0}',
            200,
            headers: json,
          );
        default:
          return http.Response('{"message":"nope"}', 404, headers: json);
      }
    });
    final store = testStore(
      syncRepo: InMemoryAxoSyncRepository(),
      apiFactory: (server) => AxoApi(server: server, client: client),
    );
    await store.load();
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpParentSettings(tester, store);
    await openParentSetting(tester, const Key('settings-parent-link'));

    await tester.enterText(
      find.byKey(const Key('sync-code-field')),
      'ABCD1234',
    );
    await tester.tap(find.byKey(const Key('sync-connect')));
    await tester.pumpAndSettle();

    expect(claims, hasLength(1));
    expect(claims.single['code'], 'ABCD1234');
    expect(store.isLinked, isTrue);
    expect(store.sync.serverUri, AppConfig.defaultServerUri);
    expect(find.text(AppConfig.defaultServerUri.authority), findsOneWidget);
    expect(find.byKey(const Key('sync-send')), findsOneWidget);
  });

  testWidgets('a day verified on refresh shows its own completion dialog', (
    tester,
  ) async {
    const yesterday = '2026-12-11';
    final client = MockClient((request) async {
      if (request.url.path == '/api/axo/changes') {
        return http.Response(
          jsonEncode({
            'serverTime': '2026-12-12T08:30:00Z',
            'tasks': <Object>[],
            'taskStatuses': [
              {'taskId': 'mon-1', 'day': yesterday, 'status': 'verified'},
              {'taskId': 'mon-2', 'day': yesterday, 'status': 'verified'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response(
        '{}',
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final store = testStore(
      now: () => DateTime(2026, 12, 12, 10, 30),
      syncRepo: InMemoryAxoSyncRepository(
        const AxoSyncSnapshot(
          server: 'https://axo.example.com',
          deviceId: 'dev1',
        ),
        'axo_test',
      ),
      apiFactory: (server) => AxoApi(server: server, client: client),
      days: {
        yesterday: const TaskSnapshot(
          day: yesterday,
          tasks: [
            HabitTask(
              id: 'mon-1',
              title: 'Полити квіти',
              points: 3,
              icon: 'star',
              status: TaskStatus.submitted,
            ),
            HabitTask(
              id: 'mon-2',
              title: 'Скласти рюкзак',
              points: 2,
              icon: 'bag',
              status: TaskStatus.submitted,
            ),
          ],
        ),
      },
    );
    await store.load();
    await tester.pumpWidget(AxolotlApp(store: store));
    // The mascot keeps animating, so settle by hand rather than waiting for a
    // quiet frame.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.byKey(const Key('completion-bonus-dialog')), findsOneWidget);
    expect(find.byKey(const Key('completion-bonus-day')), findsOneWidget);
    expect(find.textContaining('11 грудня'), findsOneWidget);

    await tester.tap(find.byKey(const Key('completion-bonus-ok')));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.byKey(const Key('completion-bonus-dialog')), findsNothing);
    expect(store.pendingDayBonuses, isEmpty);
  });

  testWidgets('parent settings are grouped into labelled sections', (
    tester,
  ) async {
    final store = testStore();
    await store.load();
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpParentSettings(tester, store);

    for (final name in [
      'settings-group-tasks',
      'settings-group-points',
      'settings-group-routine',
      'settings-group-sync',
      'settings-group-app',
    ]) {
      expect(find.byKey(Key(name)), findsOneWidget, reason: name);
    }
    expect(find.text(S.settingsGroupTasks.toUpperCase()), findsOneWidget);
    expect(find.text(S.settingsGroupPoints.toUpperCase()), findsOneWidget);

    double top(Finder finder) => tester.getTopLeft(finder).dy;

    // Every tile sits inside its own block, not above the next header.
    const groups = {
      'settings-group-tasks': ['settings-daily-tasks', 'settings-goals'],
      'settings-group-points': [
        'settings-bonus-points',
        'completion-bonus-settings',
        'penalty-settings',
      ],
      'settings-group-routine': [
        'settings-reminders',
        'day-highlight-settings',
        'settings-timer',
        'game-limit-settings',
      ],
      'settings-group-sync': ['settings-parent-link', 'settings-backup'],
      'settings-group-app': ['settings-language', 'settings-password'],
    };
    const order = [
      'settings-group-tasks',
      'settings-group-points',
      'settings-group-routine',
      'settings-group-sync',
      'settings-group-app',
    ];
    for (var i = 0; i < order.length; i++) {
      final header = find.byKey(Key(order[i]));
      for (final tile in groups[order[i]]!) {
        final tileTop = top(find.byKey(Key(tile)));
        expect(tileTop, greaterThan(top(header)), reason: tile);
        if (i + 1 < order.length) {
          expect(
            tileTop,
            lessThan(top(find.byKey(Key(order[i + 1])))),
            reason: '$tile belongs above ${order[i + 1]}',
          );
        }
      }
    }
  });

  testWidgets('task tile keeps its fixed height even for a long title', (
    tester,
  ) async {
    final clock = DateTime(2026, 8, 26, 9);
    final store = testStore(
      tasks: const [
        HabitTask(id: 'short', title: 'Читати', points: 3, icon: 'read'),
        HabitTask(
          id: 'long',
          title: 'Дуже довга назва завдання, яка не вміщається в один рядок',
          points: 3,
          icon: 'read',
        ),
      ],
      now: () => clock,
    );
    await store.load();
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AxolotlApp(store: store));
    await tester.pump();

    final tiles = find.byType(TaskTile);
    expect(tiles, findsNWidgets(2));
    final shortTile = tester.getSize(tiles.at(0));
    final longTile = tester.getSize(tiles.at(1));

    // The tile measures 128 for the card plus 12 of bottom gap.
    expect(shortTile.height, TaskTile.height + 12);
    expect(
      longTile.height,
      shortTile.height,
      reason: 'a long title does not grow the card',
    );
    expect(
      tester.getSize(find.byType(CircleAvatar).first),
      const Size(48, 48),
      reason: 'full-size status icon',
    );
  });

  testWidgets('linked parent settings show the server and send button', (
    tester,
  ) async {
    final store = testStore(
      syncRepo: InMemoryAxoSyncRepository(
        AxoSyncSnapshot(
          server: 'https://axo.example.com',
          deviceId: 'dev1',
          deviceName: 'Марта',
        ),
        'axo_test',
      ),
    );
    await store.load();
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpParentSettings(tester, store);

    expect(find.text('Марта'), findsOneWidget);

    await openParentSetting(tester, const Key('settings-parent-link'));

    expect(find.text('axo.example.com'), findsOneWidget);
    expect(find.byKey(const Key('sync-send')), findsOneWidget);
    expect(find.byKey(const Key('sync-unlink')), findsOneWidget);
    expect(find.byKey(const Key('sync-code-field')), findsNothing);
  });

  testWidgets('a phone a parent unlinked asks for a new code again', (
    tester,
  ) async {
    final client = MockClient((request) async {
      const json = {'content-type': 'application/json; charset=utf-8'};
      return http.Response('{"message":"denied"}', 401, headers: json);
    });
    final store = testStore(
      syncRepo: InMemoryAxoSyncRepository(
        const AxoSyncSnapshot(
          server: 'https://axo.example.com',
          deviceId: 'dev1',
          deviceName: 'Марта',
        ),
        'axo_test',
      ),
      apiFactory: (server) => AxoApi(server: server, client: client),
    );
    await store.load();
    await store.syncNow();

    expect(store.syncRevoked, isTrue);
    // The record id stays, so a new code can reclaim the child's history.
    expect(store.sync.deviceId, 'dev1');

    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpParentSettings(tester, store);
    await openParentSetting(tester, const Key('settings-parent-link'));

    expect(find.byKey(const Key('sync-code-field')), findsOneWidget);
    expect(find.text(S.linkUnauthorized), findsOneWidget);
    expect(find.byKey(const Key('sync-send')), findsNothing);
    expect(find.byKey(const Key('sync-unlink')), findsNothing);
  });
}
