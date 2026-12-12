import 'package:axo_parent/models.dart';
import 'package:axo_parent/screens/children_screen.dart';
import 'package:axo_parent/theme.dart';
import 'package:axo_parent/util/dates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_api.dart';

Widget _wrap(FakeAxoApi api) {
  return MaterialApp(
    theme: buildAxoTheme(),
    home: ChildrenScreen(api: api, onSignedOut: () {}),
  );
}

void main() {
  testWidgets('shows the family name above the children', (tester) async {
    final api = FakeAxoApi(
      family: const Family(id: 'fam1', name: 'The Smiths'),
      devices: const [ChildDevice(id: 'dev1', name: 'Mia')],
    );

    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('family-name')), findsOneWidget);
    expect(find.text('The Smiths'), findsOneWidget);
    expect(find.byKey(const Key('no-family')), findsNothing);
  });

  testWidgets('a parent without a family is told so instead of a blank list', (
    tester,
  ) async {
    final api = FakeAxoApi(family: null, devices: const []);

    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('no-family')), findsOneWidget);
    expect(find.byKey(const Key('family-name')), findsNothing);
    expect(find.byKey(const Key('link-child-cta')), findsNothing);
  });

  testWidgets('shows a card per child with points and today progress', (
    tester,
  ) async {
    final api = FakeAxoApi(
      devices: [
        ChildDevice(
          id: 'dev1',
          name: 'Mia',
          platform: 'android',
          lastUploadAt: DateTime(2026, 12, 12, 8, 5),
        ),
        const ChildDevice(id: 'dev2', name: 'Theo', platform: 'ios'),
      ],
      states: {
        'dev1': const DeviceState(points: 42, axoBond: 70),
        'dev2': const DeviceState(points: 7),
      },
      days: {
        'dev1': [
          DayRecord(
            day: dayKey(DateTime.now()),
            completed: 3,
            total: 5,
            bonus: true,
            highlight: 'Great morning',
          ),
        ],
      },
    );

    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('child-card-dev1')), findsOneWidget);
    expect(find.byKey(const Key('child-card-dev2')), findsOneWidget);
    expect(find.text('Mia'), findsOneWidget);
    expect(find.text('Theo'), findsOneWidget);
    expect(find.text('42 pts'), findsOneWidget);
    expect(find.text('Today 3/5'), findsOneWidget);
    expect(find.text('No day yet'), findsOneWidget);
    expect(find.textContaining('Android'), findsOneWidget);
    expect(find.textContaining('Last upload 12 Dec, 08:05'), findsOneWidget);
  });

  testWidgets('leaves unlinked children out of the list', (tester) async {
    final api = FakeAxoApi(
      devices: [
        const ChildDevice(id: 'dev1', name: 'Mia', platform: 'android'),
        ChildDevice(
          id: 'dev2',
          name: 'Theo',
          platform: 'android',
          unlinkedAt: DateTime.utc(2026, 12, 12, 20, 30),
        ),
      ],
    );

    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('child-card-dev1')), findsOneWidget);
    expect(find.byKey(const Key('child-card-dev2')), findsNothing);
    expect(find.text('Theo'), findsNothing);
    // Not the empty state either: one child is still linked.
    expect(find.byKey(const Key('link-child-cta')), findsNothing);
  });

  testWidgets('a family whose only child was unlinked gets the empty state', (
    tester,
  ) async {
    final api = FakeAxoApi(
      devices: [
        ChildDevice(
          id: 'dev1',
          name: 'Mia',
          platform: 'android',
          unlinkedAt: DateTime.utc(2026, 12, 12, 20, 30),
        ),
      ],
    );

    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('child-card-dev1')), findsNothing);
    expect(find.text('No children linked yet'), findsOneWidget);
    expect(find.byKey(const Key('link-child-cta')), findsOneWidget);
  });

  testWidgets('unlinking from a card drops it from the list', (tester) async {
    final api = FakeAxoApi(
      devices: const [
        ChildDevice(id: 'dev1', name: 'Mia', platform: 'android'),
        ChildDevice(id: 'dev2', name: 'Theo', platform: 'android'),
      ],
    );

    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('child-card-dev1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('child-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('unlink-child')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('unlink-child-confirm')));
    await tester.pumpAndSettle();

    expect(api.unlinkedDeviceIds, ['dev1']);
    expect(find.byKey(const Key('child-card-dev1')), findsNothing);
    expect(find.byKey(const Key('child-card-dev2')), findsOneWidget);
    expect(find.text('Mia is unlinked.'), findsOneWidget);
  });

  testWidgets('empty state offers the link CTA', (tester) async {
    final api = FakeAxoApi();
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    expect(find.text('No children linked yet'), findsOneWidget);
    expect(find.byKey(const Key('link-child-cta')), findsOneWidget);
  });

  testWidgets('the link CTA opens the QR screen', (tester) async {
    final api = FakeAxoApi();
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('link-child-cta')));
    await tester.pumpAndSettle();

    expect(find.text('Link a child'), findsOneWidget);
    expect(find.byKey(const Key('link-qr')), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}
