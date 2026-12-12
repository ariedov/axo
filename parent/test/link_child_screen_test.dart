import 'package:axo_parent/models.dart';
import 'package:axo_parent/screens/link_child_screen.dart';
import 'package:axo_parent/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'fake_api.dart';

const _link = LinkCode(
  id: 'lc1',
  code: '428913',
  url: 'axo://link?code=428913',
);

Widget _host(FakeAxoApi api, void Function(bool?) onResult) {
  return MaterialApp(
    theme: buildAxoTheme(),
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: FilledButton(
            onPressed: () async {
              final result = await Navigator.of(context).push<bool>(
                MaterialPageRoute(builder: (_) => LinkChildScreen(api: api)),
              );
              onResult(result);
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
}

/// The link screen polls every two seconds, so `pumpAndSettle` would never
/// settle; advance the fake clock in small steps instead.
Future<void> _flush(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 120));
  }
}

Future<void> _open(
  WidgetTester tester,
  FakeAxoApi api,
  void Function(bool?) f,
) async {
  await tester.pumpWidget(_host(api, f));
  await tester.tap(find.text('open'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await _flush(tester);
}

void main() {
  testWidgets('renders the QR and the short code', (tester) async {
    final api = FakeAxoApi()..nextLinkCode = _link;
    await _open(tester, api, (_) {});

    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.byKey(const Key('link-qr')), findsOneWidget);
    expect(find.text('428913'), findsOneWidget);
    expect(find.textContaining('Waiting for the child device'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('pops with true once the code is claimed', (tester) async {
    final api = FakeAxoApi()..nextLinkCode = _link;
    bool? result;
    api.polledLinkCode = _link.copyWith(status: 'claimed', deviceId: 'dev1');

    await _open(tester, api, (value) => result = value);
    await tester.pump(const Duration(seconds: 2));
    await _flush(tester);
    await tester.pump(const Duration(milliseconds: 400));

    expect(api.linkPollCount, greaterThanOrEqualTo(1));
    expect(result, isTrue);
    expect(find.byType(QrImageView), findsNothing);
  });

  testWidgets('shows the expired state and can regenerate', (tester) async {
    final api = FakeAxoApi()..nextLinkCode = _link;
    api.polledLinkCode = _link.copyWith(status: 'expired');

    await _open(tester, api, (_) {});
    await tester.pump(const Duration(seconds: 2));
    await _flush(tester);

    expect(
      find.text('This code expired, generate a new code.'),
      findsOneWidget,
    );

    api.polledLinkCode = null;
    await tester.tap(find.byKey(const Key('link-regenerate')));
    await tester.pump();

    expect(find.byKey(const Key('link-qr')), findsOneWidget);
    expect(find.text('428913'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('cancel deletes the code and pops with false', (tester) async {
    final api = FakeAxoApi()..nextLinkCode = _link;
    bool? result;
    api.polledLinkCode = _link;

    await _open(tester, api, (value) => result = value);
    await tester.ensureVisible(find.byKey(const Key('link-cancel')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('link-cancel')));
    await _flush(tester);
    await tester.pump(const Duration(milliseconds: 400));

    expect(api.linkDeleted, isTrue);
    expect(result, isFalse);
  });
}
