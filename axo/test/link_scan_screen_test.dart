import 'dart:convert';

import 'package:app/data/app_language.dart';
import 'package:app/data/axo_api.dart';
import 'package:app/data/axo_sync_repository.dart';
import 'package:app/data/day_history_repository.dart';
import 'package:app/data/game_plays.dart';
import 'package:app/data/goal_repository.dart';
import 'package:app/data/models.dart';
import 'package:app/data/parent_auth.dart';
import 'package:app/data/points_repository.dart';
import 'package:app/data/task_repository.dart';
import 'package:app/data/today.dart';
import 'package:app/screens/link_scan_screen.dart';
import 'package:app/screens/parent_settings_screen.dart';
import 'package:app/state/habit_scope.dart';
import 'package:app/state/habit_store.dart';
import 'package:app/strings.dart';
import 'package:app/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final _now = DateTime(2026, 12, 12, 14, 30);

/// Records what the scanner claimed, like the real kid-side endpoints.
class FakeBackend {
  FakeBackend({this.claimStatus = 200});

  int claimStatus;
  final claims = <Map<String, dynamic>>[];

  static const _json = {'content-type': 'application/json; charset=utf-8'};

  late final http.Client client = MockClient((request) async {
    switch (request.url.path) {
      case '/api/axo/link/claim':
        claims.add(jsonDecode(request.body) as Map<String, dynamic>);
        if (claimStatus != 200) {
          return http.Response(
            '{"message":"not found"}',
            claimStatus,
            headers: _json,
          );
        }
        return http.Response(
          jsonEncode({
            'deviceId': 'dev1',
            'deviceName': 'Axo',
            'token': 'axo_test',
            'server': request.url.origin,
          }),
          200,
          headers: _json,
        );
      case '/api/axo/changes':
        return http.Response(
          jsonEncode({
            'serverTime': '2026-12-12T12:30:00Z',
            'tasks': <Object>[],
            'taskStatuses': <Object>[],
          }),
          200,
          headers: _json,
        );
      case '/api/axo/upload':
        return http.Response(
          '{"days":1,"tasks":1,"statuses":1}',
          200,
          headers: _json,
        );
      default:
        return http.Response('{"message":"nope"}', 404, headers: _json);
    }
  });

  AxoApi api(Uri server) => AxoApi(server: server, client: client);
}

HabitStore buildStore(FakeBackend backend, {AxoSyncRepository? syncRepo}) {
  return HabitStore(
    pointsRepo: InMemoryPointsRepository(5),
    taskRepo: InMemoryTaskRepository(
      TaskSnapshot(
        day: todayStamp(_now),
        tasks: const [
          HabitTask(id: 'read', title: 'Читати', points: 5, icon: 'book'),
        ],
      ),
      now: () => _now,
    ),
    parentAuth: InMemoryParentAuth('4826'),
    gamePlays: InMemoryGamePlaysRepository(),
    goalRepo: InMemoryGoalRepository(),
    historyRepo: InMemoryDayHistoryRepository(const DayHistory()),
    syncRepo: syncRepo,
    apiFactory: backend.api,
    celebrateFor: Duration.zero,
    now: () => _now,
  );
}

/// Stands in for the camera: a button reports [payload] as scanned text.
LinkCameraBuilder fakeCamera(String payload) {
  return (context, onDetect) => Center(
    child: TextButton(
      key: const Key('fake-scan'),
      onPressed: () => onDetect(payload),
      child: const Text('fake camera'),
    ),
  );
}

Widget scanApp(HabitStore store, LinkCameraBuilder camera) {
  return HabitScope(
    store: store,
    child: MaterialApp(
      theme: AppTheme.cute,
      home: LinkScanScreen(cameraBuilder: camera),
    ),
  );
}

void main() {
  setUp(() => S.language = AppLanguage.uk);

  testWidgets('scanning a parent QR code links the phone after confirmation', (
    tester,
  ) async {
    final backend = FakeBackend();
    final store = buildStore(backend);

    await tester.pumpWidget(
      scanApp(store, fakeCamera('https://axo.test/link/ABCDEFGHJKLM')),
    );
    await tester.tap(find.byKey(const Key('fake-scan')));
    await tester.pumpAndSettle();

    // The parent is shown which server and code were read before anything is
    // claimed.
    expect(find.byKey(const Key('scan-connect')), findsOneWidget);
    expect(find.textContaining('ABCDEFGHJKLM'), findsOneWidget);
    expect(find.textContaining('axo.test'), findsOneWidget);
    expect(backend.claims, isEmpty);
    expect(store.isLinked, isFalse);

    await tester.tap(find.byKey(const Key('scan-connect')));
    await tester.pumpAndSettle();

    expect(backend.claims.single['code'], 'ABCDEFGHJKLM');
    expect(store.isLinked, isTrue);
    expect(store.sync.serverUri.toString(), 'https://axo.test');
    expect(find.byKey(const Key('scan-done')), findsOneWidget);
    expect(find.textContaining('Axo'), findsWidgets);
  });

  testWidgets('a QR code from another app keeps the scanner open', (
    tester,
  ) async {
    final backend = FakeBackend();
    final store = buildStore(backend);

    await tester.pumpWidget(
      scanApp(store, fakeCamera('https://example.com/x')),
    );
    await tester.tap(find.byKey(const Key('fake-scan')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('fake-scan')), findsOneWidget);
    expect(find.byKey(const Key('scan-connect')), findsNothing);
    expect(backend.claims, isEmpty);
  });

  testWidgets('a rejected code shows the reason and offers another scan', (
    tester,
  ) async {
    final backend = FakeBackend(claimStatus: 404);
    final store = buildStore(backend);

    await tester.pumpWidget(
      scanApp(store, fakeCamera('https://axo.test/link/ABCDEFGHJKLM')),
    );
    await tester.tap(find.byKey(const Key('fake-scan')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('scan-connect')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('scan-error')), findsOneWidget);
    expect(find.text(S.linkBadCode), findsOneWidget);
    expect(store.isLinked, isFalse);

    await tester.tap(find.byKey(const Key('scan-again')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fake-scan')), findsOneWidget);
  });

  testWidgets('parent settings offer the scanner beside the code field', (
    tester,
  ) async {
    final store = buildStore(FakeBackend());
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

    final tile = find.byKey(const Key('settings-parent-link'));
    await tester.scrollUntilVisible(
      tile,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(tile);
    await tester.pump();
    await tester.tap(tile);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('sync-scan')), findsOneWidget);
    expect(find.byKey(const Key('sync-connect')), findsOneWidget);
  });
}
