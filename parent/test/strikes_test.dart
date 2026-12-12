import 'package:axo_parent/data/app_language.dart';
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

/// The strikes card sits below the task lists, past the first screenful.
Future<void> _tapStrikes(WidgetTester tester, String key) async {
  final target = find.byKey(Key(key));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

StrikeCommand _command(
  String id,
  StrikeAction action, {
  bool applied = false,
  DateTime? at,
}) {
  final created = at ?? DateTime(2026, 12, 11, 18, 20);
  return StrikeCommand(
    id: id,
    action: action,
    by: 'dad@example.com',
    createdAt: created,
    appliedAt: applied ? created.add(const Duration(minutes: 2)) : null,
  );
}

void main() {
  test('parses a strike command, pending until appliedAt is set', () {
    final pending = StrikeCommand.fromJson({
      'id': 'c1',
      'action': 'add',
      'by': 'dad@example.com',
      'appliedAt': '',
      'created': '2026-12-11 18:20:00.000Z',
    });
    expect(pending.action, StrikeAction.add);
    expect(pending.isPending, isTrue);
    expect(pending.createdAt, isNotNull);

    final applied = StrikeCommand.fromJson({
      'id': 'c2',
      'action': 'clear',
      'appliedAt': '2026-12-11 18:22:00.000Z',
    });
    expect(applied.action, StrikeAction.clear);
    expect(applied.isPending, isFalse);
    expect(StrikeCommand.fromJson({'id': 'c3'}).action, StrikeAction.add);
  });

  test('reads the strike fields the phone uploads', () {
    final state = DeviceState.fromJson({
      'points': 40,
      'strikes': 2,
      'strikeDay': '2026-12-11',
      'penaltyPoints': 5,
    });
    expect(state.strikes, 2);
    expect(state.strikeDay, '2026-12-11');
    expect(state.penaltyPoints, 5);
    expect(DeviceState.fromJson({'strikeDay': ''}).strikeDay, isNull);
  });

  testWidgets('shows the strike count out of the threshold', (tester) async {
    final api = FakeAxoApi(
      states: {
        'dev1': const DeviceState(
          strikes: 2,
          strikeDay: '2026-12-11',
          penaltyPoints: 5,
        ),
      },
    );
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('strike-count')), findsOneWidget);
    expect(find.text('2/3'), findsOneWidget);
    expect(find.text('2 strikes'), findsOneWidget);
    expect(find.text('Last strike: 11 Dec'), findsOneWidget);
    expect(find.text('3 strikes cost 5 points'), findsOneWidget);
  });

  testWidgets('a child with no strikes reads as none', (tester) async {
    final api = FakeAxoApi(states: {'dev1': const DeviceState(strikes: 0)});
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    expect(find.text('0/3'), findsOneWidget);
    expect(find.text('No strikes'), findsOneWidget);
    expect(find.byKey(const Key('strike-day')), findsNothing);
  });

  testWidgets('giving a strike asks first, then queues it', (tester) async {
    final api = FakeAxoApi(states: {'dev1': const DeviceState(strikes: 0)});
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    await _tapStrikes(tester, 'strike-add');
    expect(find.text('Add a strike?'), findsOneWidget);

    await tester.tap(find.byKey(const Key('strike-confirm')));
    await tester.pumpAndSettle();

    expect(api.strikeRequests.single.action, StrikeAction.add);
    expect(api.strikeRequests.single.deviceId, 'dev1');
    expect(
      find.text('Strike added — waiting for your child’s phone.'),
      findsOneWidget,
    );
    // The command shows up as still waiting for the phone.
    expect(find.byKey(const Key('strike-command-cmd-1')), findsOneWidget);
    expect(find.textContaining('pending'), findsWidgets);
  });

  testWidgets('cancelling the dialog sends nothing', (tester) async {
    final api = FakeAxoApi(states: {'dev1': const DeviceState(strikes: 1)});
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    await _tapStrikes(tester, 'strike-add');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(api.strikeRequests, isEmpty);
  });

  testWidgets('clearing strikes needs at least one strike', (tester) async {
    final api = FakeAxoApi(states: {'dev1': const DeviceState(strikes: 0)});
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    final button = tester.widget<OutlinedButton>(
      find.byKey(const Key('strike-clear')),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('clearing strikes queues a clear command', (tester) async {
    final api = FakeAxoApi(
      states: {'dev1': const DeviceState(strikes: 2)},
      strikeCommands: {
        'dev1': [_command('old', StrikeAction.add, applied: true)],
      },
    );
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    await _tapStrikes(tester, 'strike-clear');
    expect(find.text('Clear all strikes?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('strike-confirm')));
    await tester.pumpAndSettle();

    expect(api.strikeRequests.single.action, StrikeAction.clear);
    expect(find.byKey(const Key('strike-command-old')), findsOneWidget);
  });

  testWidgets('recent commands say whether the phone ran them', (tester) async {
    final api = FakeAxoApi(
      states: {'dev1': const DeviceState(strikes: 1)},
      strikeCommands: {
        'dev1': [
          _command('waiting', StrikeAction.add),
          _command('done', StrikeAction.clear, applied: true),
        ],
      },
    );
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    expect(
      find.text('Strike added · 11 Dec, 18:20 · dad@example.com · pending'),
      findsOneWidget,
    );
    expect(
      find.text('Strikes cleared · 11 Dec, 18:20 · dad@example.com · applied'),
      findsOneWidget,
    );
  });

  testWidgets('the card disappears on a backend without strike commands', (
    tester,
  ) async {
    final api = FakeAxoApi(
      states: {'dev1': const DeviceState(strikes: 1)},
      strikesMissing: true,
    );
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('strike-add')), findsNothing);
    expect(find.byKey(const Key('strike-count')), findsNothing);
    // The rest of the screen survives.
    expect(find.text('Mandatory'), findsOneWidget);
  });

  testWidgets('the card is Ukrainian by default', (tester) async {
    S.language = AppLanguage.uk;
    addTearDown(() => S.language = AppLanguage.en);
    final api = FakeAxoApi(
      states: {
        'dev1': const DeviceState(strikes: 1, penaltyPoints: 5),
      },
    );
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    expect(find.text('Страйки'), findsOneWidget);
    expect(find.text('1/3'), findsOneWidget);
    expect(find.text('1 страйк'), findsOneWidget);
    expect(find.text('3 страйки — мінус 5 балів'), findsOneWidget);
    expect(find.text('Додати страйк'), findsOneWidget);
    expect(find.text('Скасувати страйки'), findsOneWidget);
  });
}
