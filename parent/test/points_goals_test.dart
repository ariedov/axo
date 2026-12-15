import 'package:axo_parent/models.dart';
import 'package:axo_parent/screens/child_screen.dart';
import 'package:axo_parent/strings.dart';
import 'package:axo_parent/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_api.dart';

const _device = ChildDevice(id: 'dev1', name: 'Mia', platform: 'android');

Widget _wrap(FakeAxoApi api) => MaterialApp(
  theme: buildAxoTheme(),
  home: ChildScreen(api: api, device: _device),
);

Future<void> _scrollToKey(WidgetTester tester, String key) async {
  final target = find.byKey(Key(key));
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final target = find.byKey(Key(key));
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

PointCommand _command(
  String id,
  int delta,
  String title, {
  bool applied = false,
  DateTime? at,
}) {
  final created = at ?? DateTime(2026, 12, 11, 18, 20);
  return PointCommand(
    id: id,
    delta: delta,
    title: title,
    by: 'dad@example.com',
    createdAt: created,
    appliedAt: applied ? created.add(const Duration(minutes: 2)) : null,
  );
}

void main() {
  test('parses point commands, signed and pending until applied', () {
    final pending = PointCommand.fromJson({
      'id': 'p1',
      'delta': 5,
      'title': 'Helped with dishes',
      'by': 'dad@example.com',
      'appliedAt': '',
      'created': '2026-12-11 18:20:00.000Z',
    });
    expect(pending.delta, 5);
    expect(pending.isAward, isTrue);
    expect(pending.amount, 5);
    expect(pending.isPending, isTrue);
    expect(pending.createdAt, isNotNull);

    final applied = PointCommand.fromJson({
      'id': 'p2',
      'delta': -3,
      'title': 'Extra game round',
      'appliedAt': '2026-12-11 18:22:00.000Z',
    });
    expect(applied.isAward, isFalse);
    expect(applied.amount, 3);
    expect(applied.isPending, isFalse);
  });

  test('parses goals and treats a blank completedOn as active', () {
    final active = AxoGoal.fromJson({
      'id': 'rec1',
      'goalId': 'g1',
      'title': 'Ice cream',
      'cost': 50,
      'icon': 'gift',
      'completedOn': '',
      'archived': false,
    });
    expect(active.isCompleted, isFalse);
    expect(active.cost, 50);

    final done = AxoGoal.fromJson({
      'id': 'rec2',
      'goalId': 'g2',
      'title': 'Park',
      'cost': 100,
      'completedOn': '2026-12-10',
      'source': 'parent',
    });
    expect(done.isCompleted, isTrue);
    expect(done.source, 'parent');
  });

  testWidgets('points card shows the balance and recent changes', (
    tester,
  ) async {
    final api = FakeAxoApi(
      states: {'dev1': const DeviceState(points: 20)},
      pointCommands: {
        'dev1': [
          _command('p1', 5, 'Helped with dishes'),
          _command('p2', -2, 'Extra game round', applied: true),
        ],
      },
    );
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();
    await _scrollToKey(tester, 'points-balance');

    expect(find.byKey(const Key('points-balance')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('points-balance'))).data,
      '20',
    );
    expect(
      find.text(
        '+5 points · Helped with dishes · 11 Dec, 18:20 · '
        'dad@example.com · pending',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        '-2 points · Extra game round · 11 Dec, 18:20 · '
        'dad@example.com · applied',
      ),
      findsOneWidget,
    );
  });

  testWidgets('awarding points requires an amount and a reason', (
    tester,
  ) async {
    final api = FakeAxoApi(states: {'dev1': const DeviceState(points: 20)});
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();
    await _scrollToKey(tester, 'points-award');

    await _tapKey(tester, 'points-award');
    expect(find.text('Award points'), findsWidgets);

    await _tapKey(tester, 'points-confirm');
    expect(find.text('Enter a whole number from 1 to 1000.'), findsOneWidget);
    expect(find.text('Say what the points are for.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('points-amount-field')), '5');
    await tester.enterText(
      find.byKey(const Key('points-reason-field')),
      'Helped with dishes',
    );
    await _tapKey(tester, 'points-confirm');

    final request = api.pointRequests.single;
    expect(request.deviceId, 'dev1');
    expect(request.delta, 5);
    expect(request.title, 'Helped with dishes');
    expect(
      find.text('Points awarded — waiting for your child’s phone.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('point-command-pcmd-1')), findsOneWidget);
  });

  testWidgets('retracting points queues a negative delta with the reason', (
    tester,
  ) async {
    final api = FakeAxoApi(states: {'dev1': const DeviceState(points: 20)});
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();
    await _scrollToKey(tester, 'points-retract');

    await _tapKey(tester, 'points-retract');
    await tester.enterText(find.byKey(const Key('points-amount-field')), '3');
    await tester.enterText(
      find.byKey(const Key('points-reason-field')),
      'Extra game round',
    );
    await _tapKey(tester, 'points-confirm');

    final request = api.pointRequests.single;
    expect(request.delta, -3);
    expect(request.title, 'Extra game round');
    expect(
      find.text('Points taken away — waiting for your child’s phone.'),
      findsOneWidget,
    );
  });

  testWidgets('cancelling the point dialog sends nothing', (tester) async {
    final api = FakeAxoApi(states: {'dev1': const DeviceState(points: 20)});
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    await _tapKey(tester, 'points-award');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(api.pointRequests, isEmpty);
  });

  testWidgets('an older backend hides the points card but keeps the rest', (
    tester,
  ) async {
    final api = FakeAxoApi(
      states: {'dev1': const DeviceState(points: 20)},
      pointsMissing: true,
    );
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();
    expect(find.text('Mandatory'), findsOneWidget);
    await _scrollToKey(tester, 'goal-add');

    expect(find.byKey(const Key('points-award')), findsNothing);
    expect(find.byKey(const Key('points-balance')), findsNothing);
    expect(find.byKey(const Key('goal-add')), findsOneWidget);
  });

  testWidgets('goals card lists goals and a parent can create one', (
    tester,
  ) async {
    final api = FakeAxoApi(
      states: {'dev1': const DeviceState(points: 20)},
      goals: {
        'dev1': const [
          AxoGoal(
            recordId: 'rec1',
            goalId: 'ice',
            title: 'Ice cream',
            cost: 50,
            icon: 'gift',
          ),
        ],
      },
    );
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();
    await _scrollToKey(tester, 'goal-add');

    expect(find.byKey(const Key('goal-ice')), findsOneWidget);
    expect(find.text('Ice cream'), findsOneWidget);
    expect(find.textContaining('50 points'), findsOneWidget);

    await _tapKey(tester, 'goal-add');
    await _tapKey(tester, 'goal-save');
    expect(find.text('Give the goal a name.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('goal-title-field')),
      'Park trip',
    );
    await tester.enterText(find.byKey(const Key('goal-cost-field')), '80');
    await _tapKey(tester, 'goal-icon-walk');
    await _tapKey(tester, 'goal-save');

    final created = api.createdGoals.single;
    expect(created.deviceId, 'dev1');
    expect(created.draft.title, 'Park trip');
    expect(created.draft.cost, 80);
    expect(created.draft.icon, 'walk');
    expect(
      RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      ).hasMatch(created.goalId),
      isTrue,
    );
    expect(find.text('Park trip'), findsOneWidget);
    expect(
      find.text('Goal “Park trip” saved — waiting for your child’s phone.'),
      findsOneWidget,
    );
  });

  testWidgets('saving an unchanged goal does not send an update', (
    tester,
  ) async {
    final api = FakeAxoApi(
      goals: {
        'dev1': const [
          AxoGoal(
            recordId: 'rec1',
            goalId: 'ice',
            title: 'Ice cream',
            cost: 50,
            icon: 'gift',
          ),
        ],
      },
    );
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();
    await _tapKey(tester, 'goal-ice');
    await _tapKey(tester, 'goal-save');

    expect(api.updatedGoals, isEmpty);
    expect(find.textContaining('Goal “'), findsNothing);
  });

  testWidgets('editing a goal keeps its record id and sends the draft', (
    tester,
  ) async {
    final api = FakeAxoApi(
      goals: {
        'dev1': const [
          AxoGoal(
            recordId: 'rec1',
            goalId: 'ice',
            title: 'Ice cream',
            cost: 50,
            icon: 'gift',
            completedOn: '2026-12-10',
          ),
        ],
      },
    );
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    await _tapKey(tester, 'goal-show-all');
    await _tapKey(tester, 'goal-ice');
    await tester.enterText(
      find.byKey(const Key('goal-title-field')),
      'Ice cream shop',
    );
    await tester.enterText(find.byKey(const Key('goal-cost-field')), '70');
    await _tapKey(tester, 'goal-save');

    final updated = api.updatedGoals.single;
    expect(updated.recordId, 'rec1');
    expect(updated.draft.title, 'Ice cream shop');
    expect(updated.draft.cost, 70);
    expect(find.text('Ice cream shop'), findsOneWidget);
  });

  testWidgets('removing a goal asks first and archives it', (tester) async {
    final api = FakeAxoApi(
      goals: {
        'dev1': const [
          AxoGoal(
            recordId: 'rec1',
            goalId: 'ice',
            title: 'Ice cream',
            cost: 50,
            icon: 'gift',
          ),
        ],
      },
    );
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    await _tapKey(tester, 'goal-ice');
    await _tapKey(tester, 'goal-remove');
    expect(find.text('Remove this goal?'), findsOneWidget);
    await _tapKey(tester, 'goal-remove-cancel');
    expect(api.archivedGoalIds, isEmpty);

    await _tapKey(tester, 'goal-remove');
    await _tapKey(tester, 'goal-remove-confirm');

    expect(api.archivedGoalIds, ['rec1']);
    expect(find.byKey(const Key('goal-ice')), findsNothing);
    expect(find.text('Goal “Ice cream” removed.'), findsOneWidget);
  });

  testWidgets('redeemed goals stay hidden behind show all goals', (
    tester,
  ) async {
    final api = FakeAxoApi(
      goals: {
        'dev1': const [
          AxoGoal(
            recordId: 'rec1',
            goalId: 'ice',
            title: 'Ice cream',
            cost: 50,
            icon: 'gift',
          ),
          AxoGoal(
            recordId: 'rec2',
            goalId: 'park',
            title: 'Park trip',
            cost: 80,
            icon: 'walk',
            completedOn: dayKeyForTest,
          ),
        ],
      },
    );
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();
    await _scrollToKey(tester, 'goal-ice');

    expect(find.byKey(const Key('goal-ice')), findsOneWidget);
    expect(find.byKey(const Key('goal-park')), findsNothing);
    expect(find.text(S.showAllGoals), findsOneWidget);

    await _tapKey(tester, 'goal-show-all');
    expect(find.byKey(const Key('goal-park')), findsOneWidget);
    expect(find.text(S.goalRedeemed), findsOneWidget);
    expect(find.text(S.showActiveGoals), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const Key('goal-show-all'))).dy,
      greaterThan(tester.getTopLeft(find.byKey(const Key('goal-park'))).dy),
    );

    await _tapKey(tester, 'goal-show-all');
    expect(find.byKey(const Key('goal-park')), findsNothing);
    expect(find.text(S.showAllGoals), findsOneWidget);
  });

  testWidgets(
    'marking a goal redeemed asks first and hides it behind show all',
    (tester) async {
      final api = FakeAxoApi(
        states: {'dev1': const DeviceState(points: 20)},
        goals: {
          'dev1': const [
            AxoGoal(
              recordId: 'rec1',
              goalId: 'ice',
              title: 'Ice cream',
              cost: 50,
              icon: 'gift',
            ),
          ],
        },
      );
      await tester.pumpWidget(_wrap(api));
      await tester.pumpAndSettle();
      await _scrollToKey(tester, 'goal-redeem-ice');

      await _tapKey(tester, 'goal-redeem-ice');
      expect(find.text(S.redeemGoalQuestion), findsOneWidget);
      await _tapKey(tester, 'goal-redeem-cancel');
      expect(api.redeemedGoalIds, isEmpty);
      expect(find.byKey(const Key('goal-ice')), findsOneWidget);

      await _tapKey(tester, 'goal-redeem-ice');
      await _tapKey(tester, 'goal-redeem-confirm');

      expect(api.redeemedGoalIds, ['rec1']);
      final commands = await api.fetchPointCommands('dev1');
      expect(commands.single.delta, -50);
      expect(commands.single.title, 'Ice cream');
      expect(find.text(S.goalMarkedRedeemed('Ice cream')), findsOneWidget);
      expect(find.byKey(const Key('goal-ice')), findsNothing);
      expect(find.byKey(const Key('goal-redeem-ice')), findsNothing);
      expect(find.text(S.showAllGoals), findsOneWidget);

      await _tapKey(tester, 'goal-show-all');
      expect(find.byKey(const Key('goal-ice')), findsOneWidget);
      expect(find.text(S.goalRedeemed), findsOneWidget);
      expect(find.byKey(const Key('goal-redeem-ice')), findsNothing);
    },
  );

  testWidgets('only a redeemed goal still offers show all goals', (
    tester,
  ) async {
    final api = FakeAxoApi(
      goals: {
        'dev1': const [
          AxoGoal(
            recordId: 'rec1',
            goalId: 'ice',
            title: 'Ice cream',
            cost: 50,
            icon: 'gift',
            completedOn: dayKeyForTest,
          ),
        ],
      },
    );
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();
    await _scrollToKey(tester, 'goal-show-all');

    expect(find.byKey(const Key('goal-ice')), findsNothing);
    expect(find.text(S.noActiveGoals), findsOneWidget);

    await _tapKey(tester, 'goal-show-all');
    expect(find.byKey(const Key('goal-ice')), findsOneWidget);
    expect(find.text(S.goalRedeemed), findsOneWidget);
  });
}

const dayKeyForTest = '2026-12-10';
