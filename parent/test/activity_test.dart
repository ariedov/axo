import 'package:axo_parent/models.dart';
import 'package:axo_parent/screens/child_screen.dart';
import 'package:axo_parent/strings.dart';
import 'package:axo_parent/theme.dart';
import 'package:axo_parent/util/dates.dart';
import 'package:axo_parent/widgets/activity_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_api.dart';

/// Calendar days back, not 24-hour steps: `Duration(days:)` across a DST
/// boundary lands on the neighbouring date.
String _dayBack(int days, [DateTime? from]) {
  final now = from ?? DateTime.now();
  return dayKey(DateTime(now.year, now.month, now.day - days));
}

const _device = ChildDevice(id: 'dev1', name: 'Mia', platform: 'android');

Widget _wrap(Widget child) => MaterialApp(
  theme: buildAxoTheme(),
  home: Scaffold(body: child),
);

GamePlay _play(String gameId, DateTime at) => GamePlay(gameId: gameId, at: at);

TimerSession _timer({
  required int elapsedMinutes,
  String status = 'completed',
  String reason = 'Reading',
  DateTime? startedAt,
}) {
  // Noon today keeps the fixture on today's calendar day even when the test
  // runs just after midnight.
  final now = DateTime.now();
  final start = startedAt ?? DateTime(now.year, now.month, now.day, 12);
  return TimerSession(
    sessionId: 's-${start.microsecondsSinceEpoch}',
    reason: reason,
    targetMillis: elapsedMinutes * 60000,
    elapsedMillis: elapsedMinutes * 60000,
    startedAt: start,
    endedAt: status == 'completed'
        ? start.add(Duration(minutes: elapsedMinutes))
        : null,
    runningSince: status == 'running' ? DateTime.now() : null,
    status: status,
  );
}

void main() {
  group('models', () {
    test('a game round parses its moment and local day', () {
      final play = GamePlay.fromJson({
        'gameId': 'memory',
        'at': '2026-12-12 09:15:00.000Z',
      });

      expect(play.gameId, 'memory');
      expect(play.at, isNotNull);
      expect(play.day, dayKey(play.at!));
      expect(play.day, isNotNull);
    });

    test('a game round without a date has no day', () {
      expect(GamePlay.fromJson({'gameId': 'memory'}).day, isNull);
      expect(GamePlay.fromJson(const {}).gameId, '');
    });

    test('a timer session counts towards the day it ended', () {
      final timer = TimerSession.fromJson({
        'sessionId': 's1',
        'reason': 'Reading',
        'targetMillis': 600000,
        'elapsedMillis': 480000,
        'startedAt': '2026-12-12 08:00:00.000Z',
        'endedAt': '2026-12-12 08:08:00.000Z',
        'status': 'completed',
      });

      expect(timer.focusedMinutes, 8);
      expect(timer.day, dayKey(timer.endedAt!));
      expect(timer.isRunning, isFalse);
    });

    test('an open session falls back to its start and counts live time', () {
      final runningSince = DateTime.now().subtract(const Duration(minutes: 5));
      final timer = TimerSession.fromJson({
        'sessionId': 's2',
        'elapsedMillis': 120000,
        'startedAt': runningSince.toUtc().toIso8601String(),
        'runningSince': runningSince.toUtc().toIso8601String(),
        'status': 'running',
      });

      expect(timer.isRunning, isTrue);
      expect(timer.day, dayKey(runningSince));
      // 2 stored minutes plus the ~5 minutes since it resumed.
      expect(timer.focusedMinutes, greaterThanOrEqualTo(7));
    });

    test('a session without dates has no day and no focus time', () {
      final timer = TimerSession.fromJson({'sessionId': 's3'});

      expect(timer.day, isNull);
      expect(timer.focusedMinutes, 0);
      expect(timer.anchor, isNull);
    });
  });

  group('ActivityCard', () {
    testWidgets('counts today rounds and names the games', (tester) async {
      final now = DateTime.now();
      final yesterday = now.subtract(const Duration(days: 1));

      await tester.pumpWidget(
        _wrap(
          ActivityCard(
            plays: [
              _play('memory', now),
              _play('memory', now),
              _play('times_tables', now),
              _play('memory', yesterday),
            ],
            timers: const [],
            today: dayKey(now),
          ),
        ),
      );

      expect(find.text(S.gamesToday), findsOneWidget);
      expect(find.textContaining('3 rounds'), findsOneWidget);
      expect(find.textContaining('Memory ×2'), findsOneWidget);
      expect(find.textContaining('Times tables ×1'), findsOneWidget);
      // Yesterday's round is not part of today's count.
      expect(find.textContaining('4 rounds'), findsNothing);
      expect(find.text(S.noFocusToday), findsOneWidget);
    });

    testWidgets('says so when nothing was played or timed', (tester) async {
      await tester.pumpWidget(
        _wrap(
          ActivityCard(
            plays: const [],
            timers: const [],
            today: dayKey(DateTime.now()),
          ),
        ),
      );

      expect(find.text(S.noGamesToday), findsOneWidget);
      expect(find.text(S.noFocusToday), findsOneWidget);
    });

    testWidgets('sums the minutes and flags a session still running', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          ActivityCard(
            plays: const [],
            timers: [
              _timer(elapsedMinutes: 12),
              _timer(elapsedMinutes: 8),
              _timer(elapsedMinutes: 5, status: 'running'),
            ],
            today: dayKey(DateTime.now()),
          ),
        ),
      );

      expect(find.textContaining('3 sessions'), findsOneWidget);
      expect(find.textContaining('25 min'), findsOneWidget);
      expect(find.textContaining(S.focusRunning), findsOneWidget);
    });
  });

  group('GoodThingsCard', () {
    testWidgets('lists notes newest first and skips empty days', (
      tester,
    ) async {
      final now = DateTime.now();

      await tester.pumpWidget(
        _wrap(
          GoodThingsCard(
            days: [
              DayRecord(day: dayKey(now), highlight: 'Helped with dinner'),
              DayRecord(day: _dayBack(1, now)),
              DayRecord(day: _dayBack(2, now), highlight: 'Was kind at school'),
            ],
          ),
        ),
      );

      expect(find.text('Helped with dinner'), findsOneWidget);
      expect(find.text('Was kind at school'), findsOneWidget);
      expect(find.text(S.noGoodThings), findsNothing);
    });

    testWidgets('shows the empty state when no day has a note', (tester) async {
      await tester.pumpWidget(
        _wrap(
          GoodThingsCard(
            days: [
              DayRecord(day: dayKey(DateTime.now())),
              DayRecord(day: dayKey(DateTime.now())),
            ],
          ),
        ),
      );

      expect(find.text(S.noGoodThings), findsOneWidget);
    });
  });

  testWidgets('the child screen shows games, focus and good things', (
    tester,
  ) async {
    final now = DateTime.now();

    final api = FakeAxoApi(
      plays: {
        'dev1': [_play('memory', now), _play('spelling', now)],
      },
      timers: {
        'dev1': [_timer(elapsedMinutes: 10)],
      },
      days: {
        'dev1': [
          DayRecord(
            day: dayKey(now),
            completed: 1,
            total: 2,
            highlight: 'Shared the last biscuit',
          ),
        ],
      },
    );

    // A tall surface so the activity sections, which sit below the fold in
    // the real layout, are actually built.
    tester.view.physicalSize = const Size(1080, 3600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAxoTheme(),
        home: ChildScreen(api: api, device: _device),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(S.activity), findsOneWidget);
    expect(find.textContaining('2 rounds'), findsOneWidget);
    expect(find.textContaining('10 min'), findsOneWidget);
    expect(find.text(S.goodThings), findsOneWidget);
    // The same note also appears in the history strip, so scope to the card.
    expect(
      find.descendant(
        of: find.byType(GoodThingsCard),
        matching: find.text('Shared the last biscuit'),
      ),
      findsOneWidget,
    );
  });
}
