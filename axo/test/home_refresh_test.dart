import 'package:app/data/axo_sync_repository.dart';
import 'package:app/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'axo_sync_test.dart' as helpers;

Future<void> settle(WidgetTester tester) async {
  for (var frame = 0; frame < 6; frame++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

Future<void> pullDown(WidgetTester tester) async {
  await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  testWidgets('pulling the home screen down asks the parent server again', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final backend = helpers.FakeBackend();
    final store = helpers.buildStore(
      syncRepo: InMemoryAxoSyncRepository(
        const AxoSyncSnapshot(
          server: 'https://axo.example.com',
          deviceId: 'dev1',
        ),
        'axo_test',
      ),
      apiFactory: backend.api,
    );
    await store.load();

    await tester.pumpWidget(AxolotlApp(store: store));
    await settle(tester);
    // The app already pulled once on start.
    expect(backend.changeSince.length, 1);

    await pullDown(tester);
    await settle(tester);

    expect(backend.changeSince.length, 2);

    store.dispose();
  });

  testWidgets('an unlinked phone pulls nothing from the network', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final backend = helpers.FakeBackend();
    final store = helpers.buildStore(apiFactory: backend.api);
    await store.load();

    await tester.pumpWidget(AxolotlApp(store: store));
    await settle(tester);
    expect(backend.changeSince, isEmpty);

    await pullDown(tester);
    await settle(tester);

    expect(backend.changeSince, isEmpty);

    store.dispose();
  });
}
