import 'dart:async';

import 'package:app/data/axo_sync_repository.dart';
import 'package:app/main.dart';
import 'package:app/strings.dart';
import 'package:app/widgets/sync_blocking_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'axo_sync_test.dart' as helpers;

void main() {
  Widget cover({required bool blocking, required VoidCallback onTap}) {
    return MaterialApp(
      home: SyncBlockingOverlay(
        blocking: blocking,
        child: Scaffold(
          body: Center(
            child: ElevatedButton(onPressed: onTap, child: const Text('tap')),
          ),
        ),
      ),
    );
  }

  testWidgets('the cover swallows taps and announces the sync', (tester) async {
    var taps = 0;
    await tester.pumpWidget(cover(blocking: true, onTap: () => taps += 1));

    await tester.tap(find.text('tap'), warnIfMissed: false);
    await tester.pump();

    expect(taps, 0);
    expect(find.byKey(SyncBlockingOverlay.blockerKey), findsOneWidget);
    expect(find.text(S.syncing), findsOneWidget);
  });

  testWidgets('lifting the cover lets the child tap again', (tester) async {
    var taps = 0;
    await tester.pumpWidget(cover(blocking: true, onTap: () => taps += 1));
    await tester.pumpWidget(cover(blocking: false, onTap: () => taps += 1));
    await tester.pump();

    await tester.tap(find.text('tap'));

    expect(taps, 1);
    expect(find.byKey(SyncBlockingOverlay.blockerKey), findsNothing);
  });

  testWidgets('the app covers itself while a sync merges, then lets go', (
    tester,
  ) async {
    final hold = Completer<void>();
    final backend = helpers.FakeBackend()..holdChanges = hold;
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
    // The app syncs on start; its answer is held, so the cover can be seen.
    await tester.pump();
    expect(find.byKey(SyncBlockingOverlay.blockerKey), findsOneWidget);

    hold.complete();
    for (var frame = 0; frame < 5; frame++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(find.byKey(SyncBlockingOverlay.blockerKey), findsNothing);

    store.dispose();
  });
}
