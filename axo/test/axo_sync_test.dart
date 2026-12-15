import 'dart:async';
import 'dart:convert';

import 'package:app/config.dart';
import 'package:app/data/axo_api.dart';
import 'package:app/data/axo_link_request.dart';
import 'package:app/data/axo_sync_repository.dart';
import 'package:app/data/day_history_repository.dart';
import 'package:app/data/game_plays.dart';
import 'package:app/data/goal_repository.dart';
import 'package:app/data/models.dart';
import 'package:app/data/parent_auth.dart';
import 'package:app/data/parent_event.dart';
import 'package:app/data/parent_events_repository.dart';
import 'package:app/data/point_commands_repository.dart';
import 'package:app/data/points_repository.dart';
import 'package:app/data/reminders.dart';
import 'package:app/data/task_repository.dart';
import 'package:app/data/today.dart';
import 'package:app/state/habit_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final _now = DateTime(2026, 12, 12, 10, 30);
final _today = todayStamp(_now);

HabitStore buildStore({
  AxoSyncRepository? syncRepo,
  AxoApi Function(Uri server)? apiFactory,
  List<HabitTask> tasks = const [],
  Map<String, TaskSnapshot> days = const {},
  int points = 0,
  List<RewardGoal> goals = const [],
  DateTime Function()? now,
  ParentEventsRepository? parentEventsRepo,
  PointCommandsRepository? pointCommandsRepo,
  ReminderScheduler? reminders,
  Future<void> Function()? reloadStorage,
}) {
  return HabitStore(
    pointsRepo: InMemoryPointsRepository(points),
    taskRepo: InMemoryTaskRepository(
      TaskSnapshot(day: _today, tasks: tasks),
      days: days,
      now: () => _now,
    ),
    parentAuth: InMemoryParentAuth('4826'),
    gamePlays: InMemoryGamePlaysRepository(),
    goalRepo: InMemoryGoalRepository([...goals]),
    pointCommandsRepo: pointCommandsRepo,
    historyRepo: InMemoryDayHistoryRepository(const DayHistory()),
    syncRepo: syncRepo,
    apiFactory: apiFactory,
    parentEventsRepo: parentEventsRepo,
    reminders: reminders,
    celebrateFor: Duration.zero,
    now: now ?? () => _now,
    reloadStorage: reloadStorage,
  );
}

/// Server that records what the kid app sent and answers with canned data.
class FakeBackend {
  FakeBackend({
    this.claimStatus = 200,
    this.changesStatus = 200,
    this.uploadStatus = 200,
    this.pushStatus = 200,
    this.changes,
  });

  int claimStatus;
  int changesStatus;
  int uploadStatus;

  /// Status the `/push/register` endpoint answers with, so a test can make a
  /// registration fail and check the retry / result flow.
  int pushStatus;
  Map<String, dynamic>? changes;

  /// Holds the `/changes` answer until completed, so a test can look at the
  /// app while a pull-merge is still running.
  Completer<void>? holdChanges;
  final claims = <Map<String, dynamic>>[];
  final uploads = <Map<String, dynamic>>[];
  final changeSince = <String?>[];
  final strikeAcks = <List<String>>[];
  final pointAcks = <List<String>>[];
  final pushRegistrations = <Map<String, dynamic>>[];
  final eventAcks = <List<String>>[];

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
        changeSince.add(request.url.queryParameters['since']);
        await holdChanges?.future;
        if (request.headers['Authorization'] != 'Bearer axo_test' ||
            changesStatus != 200) {
          return http.Response(
            '{"message":"denied"}',
            changesStatus,
            headers: _json,
          );
        }
        return http.Response(
          jsonEncode(
            changes ??
                {
                  'serverTime': '2026-12-12T08:30:00Z',
                  'tasks': <Object>[],
                  'taskStatuses': <Object>[],
                  'events': <Object>[],
                },
          ),
          200,
          headers: _json,
        );
      case '/api/axo/push/register':
        if (request.headers['Authorization'] != 'Bearer axo_test') {
          return http.Response('{"message":"denied"}', 401, headers: _json);
        }
        if (pushStatus != 200) {
          return http.Response(
            '{"message":"nope"}',
            pushStatus,
            headers: _json,
          );
        }
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        pushRegistrations.add(body);
        return http.Response(
          jsonEncode({'registered': true}),
          200,
          headers: _json,
        );
      case '/api/axo/events/applied':
        if (request.headers['Authorization'] != 'Bearer axo_test') {
          return http.Response('{"message":"denied"}', 401, headers: _json);
        }
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final ids = [
          for (final id in body['ids'] as List? ?? const []) id as String,
        ];
        eventAcks.add(ids);
        return http.Response(
          jsonEncode({'applied': ids.length}),
          200,
          headers: _json,
        );
      case '/api/axo/strikes/applied':
        if (request.headers['Authorization'] != 'Bearer axo_test') {
          return http.Response('{"message":"denied"}', 401, headers: _json);
        }
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final ids = [
          for (final id in body['ids'] as List? ?? const []) id as String,
        ];
        strikeAcks.add(ids);
        return http.Response(
          jsonEncode({'applied': ids.length}),
          200,
          headers: _json,
        );
      case '/api/axo/points/applied':
        if (request.headers['Authorization'] != 'Bearer axo_test') {
          return http.Response('{"message":"denied"}', 401, headers: _json);
        }
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final ids = [
          for (final id in body['ids'] as List? ?? const []) id as String,
        ];
        pointAcks.add(ids);
        return http.Response(
          jsonEncode({'applied': ids.length}),
          200,
          headers: _json,
        );
      case '/api/axo/upload':
        uploads.add(jsonDecode(request.body) as Map<String, dynamic>);
        if (request.headers['Authorization'] != 'Bearer axo_test' ||
            uploadStatus != 200) {
          return http.Response(
            '{"message":"denied"}',
            uploadStatus,
            headers: _json,
          );
        }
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

void main() {
  group('AxoLinkRequest', () {
    test('reads the deep link the QR page redirects to', () {
      final request = AxoLinkRequest.tryParse(
        'axo://connect?code=abcdefghjklm&server=https%3A%2F%2Faxo.example.com',
      );
      expect(request, isNotNull);
      expect(request!.code, 'ABCDEFGHJKLM');
      expect(request.server.toString(), 'https://axo.example.com');
    });

    test('reads a path form and the QR page url', () {
      final path = AxoLinkRequest.tryParse(
        'axo://connect/ABCDEF?server=https://a.io',
      );
      expect(path!.code, 'ABCDEF');

      final page = AxoLinkRequest.tryParse(
        'https://axo.example.com/link/ABCDEF',
      );
      expect(page!.code, 'ABCDEF');
      expect(page.server.toString(), 'https://axo.example.com');
    });

    test('accepts a typed code without a server', () {
      final request = AxoLinkRequest.tryParse(' abcd1234 ');
      expect(request!.code, 'ABCD1234');
      expect(request.hasServer, isFalse);
    });

    test('rejects unrelated input', () {
      expect(AxoLinkRequest.tryParse(''), isNull);
      expect(AxoLinkRequest.tryParse('hello world'), isNull);
      expect(
        AxoLinkRequest.tryParse('https://axo.example.com/settings'),
        isNull,
      );
      expect(AxoLinkRequest.tryParse('zig://connect?code=ABCDEF'), isNull);
    });
  });

  group('AxoApi', () {
    test('claims a code and uploads an export', () async {
      final backend = FakeBackend();
      final api = backend.api(Uri.parse('https://axo.example.com'));

      final device = await api.claim(code: 'ABCDEF', name: 'Axo');
      expect(device.deviceId, 'dev1');
      expect(device.token, 'axo_test');

      final summary = await api.upload(
        token: device.token,
        body: '{"app":"axo"}',
      );
      expect(summary.days, 1);
      expect(backend.uploads.single['app'], 'axo');
      api.close();
    });

    test('maps a wrong code to notFound', () async {
      final backend = FakeBackend(claimStatus: 404);
      final api = backend.api(Uri.parse('https://axo.example.com'));
      await expectLater(
        api.claim(code: 'ABCDEF'),
        throwsA(
          isA<AxoApiException>().having(
            (error) => error.error,
            'error',
            AxoApiError.notFound,
          ),
        ),
      );
      api.close();
    });
  });

  group('HabitStore parent link', () {
    test('claims a typed code alone against the default server', () async {
      final backend = FakeBackend();
      final syncRepo = InMemoryAxoSyncRepository();
      final store = buildStore(syncRepo: syncRepo, apiFactory: backend.api);
      await store.load();

      final ok = await store.connectDevice(
        AxoLinkRequest.tryParse('ABCD1234')!,
      );

      expect(ok, isTrue);
      expect(store.isLinked, isTrue);
      expect(store.sync.serverUri, AppConfig.defaultServerUri);
      expect(backend.uploads, hasLength(1));
      expect(store.syncFailure, isNull);
    });

    test('a typed code prefers the server already stored', () async {
      final backend = FakeBackend();
      final store = buildStore(
        syncRepo: InMemoryAxoSyncRepository(
          const AxoSyncSnapshot(server: 'https://axo.example.com'),
        ),
        apiFactory: backend.api,
      );
      await store.load();

      final ok = await store.connectDevice(
        AxoLinkRequest.tryParse('ABCD1234')!,
      );

      expect(ok, isTrue);
      expect(store.sync.serverUri, Uri.parse('https://axo.example.com'));
    });

    test(
      'claims the code, keeps the token and uploads the first export',
      () async {
        final backend = FakeBackend();
        final syncRepo = InMemoryAxoSyncRepository();
        final store = buildStore(
          syncRepo: syncRepo,
          apiFactory: backend.api,
          tasks: const [
            HabitTask(id: 't1', title: 'Прибрати', points: 3, icon: 'star'),
          ],
          points: 12,
        );
        await store.load();

        final ok = await store.connectDevice(
          AxoLinkRequest.tryParse(
            'axo://connect?code=ABCDEFGH&server=https%3A%2F%2Faxo.example.com',
          )!,
        );

        expect(ok, isTrue);
        expect(store.isLinked, isTrue);
        expect(syncRepo.token, 'axo_test');
        expect(syncRepo.snapshot.deviceId, 'dev1');
        expect(backend.uploads, hasLength(1));
        final uploaded = backend.uploads.single;
        expect(uploaded['app'], 'axo');
        expect(uploaded['data']['points'], 12);
        expect(store.syncFailure, isNull);
        expect(store.pendingConnect, isNull);
      },
    );

    test('keeps the link when the first upload fails', () async {
      final backend = FakeBackend(uploadStatus: 500);
      final store = buildStore(
        syncRepo: InMemoryAxoSyncRepository(),
        apiFactory: backend.api,
      );
      await store.load();
      final ok = await store.connectDevice(
        AxoLinkRequest.tryParse(
          'axo://connect?code=ABCDEFGH&server=https%3A%2F%2Faxo.example.com',
        )!,
      );
      expect(ok, isTrue);
      expect(store.isLinked, isTrue);
      expect(store.syncFailure, AxoSyncFailure.server);
    });

    test(
      'linking tells the app to register push, from any linking path',
      () async {
        final backend = FakeBackend();
        final store = buildStore(
          syncRepo: InMemoryAxoSyncRepository(),
          apiFactory: backend.api,
        );
        await store.load();
        var pushRegistrations = 0;
        store.onLinked = () async {
          pushRegistrations++;
        };
        await store.connectDevice(
          AxoLinkRequest.tryParse(
            'axo://connect?code=ABCDEFGH&server=https%3A%2F%2Faxo.example.com',
          )!,
        );
        expect(pushRegistrations, 1);
      },
    );

    test('does not link when the code is rejected', () async {
      final backend = FakeBackend(claimStatus: 404);
      final store = buildStore(
        syncRepo: InMemoryAxoSyncRepository(),
        apiFactory: backend.api,
      );
      await store.load();
      final ok = await store.connectDevice(
        AxoLinkRequest.tryParse(
          'axo://connect?code=ABCDEFGH&server=https%3A%2F%2Faxo.example.com',
        )!,
      );
      expect(ok, isFalse);
      expect(store.isLinked, isFalse);
      expect(store.syncFailure, AxoSyncFailure.codeNotFound);
    });

    test(
      'a re-link sends the device id the phone kept when a parent unlinked',
      () async {
        final backend = FakeBackend(changesStatus: 401);
        final syncRepo = InMemoryAxoSyncRepository(
          const AxoSyncSnapshot(
            server: 'https://axo.example.com',
            deviceId: 'old1',
          ),
          'axo_old',
        );
        final store = buildStore(syncRepo: syncRepo, apiFactory: backend.api);
        await store.load();

        // The parent unlinked the phone, so its old token is not accepted.
        await store.syncNow();
        expect(store.syncFailure, AxoSyncFailure.unauthorized);
        expect(store.syncRevoked, isTrue);
        expect(store.isLinked, isTrue);
        expect(store.sync.deviceId, 'old1');

        // The parent shows a new code and the server accepts again.
        backend.changesStatus = 200;
        final ok = await store.connectDevice(
          AxoLinkRequest.tryParse('ABCD1234')!,
        );

        expect(ok, isTrue);
        expect(backend.claims.single['device'], 'old1');
        expect(store.sync.deviceId, 'dev1');
        expect(store.syncRevoked, isFalse);
        expect(store.isLinked, isTrue);
      },
    );

    test('a first link sends no device id', () async {
      final backend = FakeBackend();
      final store = buildStore(
        syncRepo: InMemoryAxoSyncRepository(),
        apiFactory: backend.api,
      );
      await store.load();

      await store.connectDevice(AxoLinkRequest.tryParse('ABCD1234')!);

      expect(backend.claims.single.containsKey('device'), isFalse);
    });

    test(
      'a kid unlink forgets the device id, so the next link is fresh',
      () async {
        final backend = FakeBackend();
        final store = buildStore(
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

        await store.unlinkDevice();
        await store.connectDevice(AxoLinkRequest.tryParse('ABCD1234')!);

        expect(backend.claims.single.containsKey('device'), isFalse);
      },
    );

    test('applies parent tasks and verifications, then uploads them', () async {
      final backend = FakeBackend(
        changes: {
          'serverTime': '2026-12-12T08:30:00Z',
          'tasks': [
            {
              'taskId': 'kid-1',
              'title': 'Почистити зуби (нове)',
              'points': 5,
              'icon': 'brush',
              'optional': false,
              'todayOnly': false,
              'weekdays': <int>[],
              'archived': false,
            },
            {'taskId': 'gone', 'archived': true},
          ],
          'taskStatuses': [
            {
              'taskId': 'kid-1',
              'day': _today,
              'status': 'verified',
              'title': 'Почистити зуби (нове)',
              'points': 5,
            },
          ],
        },
      );
      final syncRepo = InMemoryAxoSyncRepository(
        AxoSyncSnapshot(server: 'https://axo.example.com', deviceId: 'dev1'),
        'axo_test',
      );
      final store = buildStore(
        syncRepo: syncRepo,
        apiFactory: backend.api,
        tasks: const [
          HabitTask(
            id: 'kid-1',
            title: 'Почистити зуби',
            points: 5,
            icon: 'brush',
          ),
          HabitTask(id: 'gone', title: 'Старе', points: 1, icon: 'star'),
        ],
      );
      await store.load();
      expect(store.tasks, hasLength(2));

      final ok = await store.syncNow();
      expect(ok, isTrue);
      expect(store.tasks.map((task) => task.id), ['kid-1']);
      final task = store.tasks.single;
      expect(task.title, 'Почистити зуби (нове)');
      expect(task.isVerified, isTrue);
      // The parent's last verification also completes the day, so the phone
      // owes the child the completion bonus and its dialog.
      final bonus = store.pendingDayBonuses.single;
      expect(bonus.day, _today);
      expect(bonus.points, greaterThan(0));
      expect(store.totalPoints, 5 + bonus.points);
      expect(store.lastAppliedTasks, 2);
      expect(store.lastAppliedStatuses, 1);
      expect(store.sync.lastSyncedAt, DateTime.utc(2026, 12, 12, 8, 30));

      final uploaded = backend.uploads.last;
      final uploadedTask =
          (uploaded['data']['taskDays'][_today]['tasks'] as List).first
              as Map<String, dynamic>;
      expect(uploadedTask['status'], 'verified');
    });

    test(
      'sends the last server time and does not double-award points',
      () async {
        final backend = FakeBackend(
          changes: {
            'serverTime': '2026-12-12T08:30:00Z',
            'tasks': <Object>[],
            'taskStatuses': [
              {'taskId': 'kid-1', 'day': _today, 'status': 'verified'},
            ],
          },
        );
        final store = buildStore(
          syncRepo: InMemoryAxoSyncRepository(
            AxoSyncSnapshot(
              server: 'https://axo.example.com',
              deviceId: 'dev1',
            ),
            'axo_test',
          ),
          apiFactory: backend.api,
          tasks: const [
            HabitTask(id: 'kid-1', title: 'Прибрати', points: 4, icon: 'star'),
          ],
        );
        await store.load();

        await store.syncNow();
        await store.syncNow();

        // The day's bonus is awarded once, with the verification, not again on
        // the second sync.
        expect(store.pendingDayBonuses, hasLength(1));
        expect(store.totalPoints, 4 + store.pendingDayBonuses.single.points);
        expect(backend.changeSince.first, isNull);
        expect(backend.changeSince.last, '2026-12-12T08:30:00.000Z');
      },
    );

    test('reports a revoked token without dropping the link', () async {
      final backend = FakeBackend(changesStatus: 401);
      final store = buildStore(
        syncRepo: InMemoryAxoSyncRepository(
          AxoSyncSnapshot(server: 'https://axo.example.com', deviceId: 'dev1'),
          'old',
        ),
        apiFactory: backend.api,
      );
      await store.load();

      final ok = await store.syncNow();

      expect(ok, isFalse);
      expect(store.syncFailure, AxoSyncFailure.unauthorized);
      expect(store.isLinked, isTrue);
      expect(backend.uploads, isEmpty);
    });

    test('unlink forgets the token and the device', () async {
      final syncRepo = InMemoryAxoSyncRepository(
        AxoSyncSnapshot(
          server: 'https://axo.example.com',
          deviceId: 'dev1',
          deviceName: 'Axo',
        ),
        'axo_test',
      );
      final store = buildStore(syncRepo: syncRepo);
      await store.load();
      expect(store.isLinked, isTrue);

      await store.unlinkDevice();

      expect(store.isLinked, isFalse);
      expect(syncRepo.token, isNull);
      expect(syncRepo.snapshot.server, isNull);
    });

    test('uploads a task change right after the debounce', () async {
      final backend = FakeBackend();
      final store = buildStore(
        syncRepo: _linkedRepo(),
        apiFactory: backend.api,
        tasks: const [
          HabitTask(id: 't1', title: 'Прибрати', points: 3, icon: 'star'),
        ],
      );
      await store.load();

      await store.submit('t1');
      expect(backend.uploads, isEmpty, reason: 'still inside the debounce');

      await _pastDebounce();
      expect(backend.uploads, hasLength(1));
      final tasks =
          backend.uploads.single['data']['taskDays'][_today]['tasks'] as List;
      expect((tasks.first as Map<String, dynamic>)['status'], 'submitted');
      store.dispose();
    });

    test('coalesces a burst of changes into one upload', () async {
      final backend = FakeBackend();
      final store = buildStore(
        syncRepo: _linkedRepo(),
        apiFactory: backend.api,
        tasks: const [
          HabitTask(id: 't1', title: 'Прибрати', points: 3, icon: 'star'),
          HabitTask(id: 't2', title: 'Читати', points: 4, icon: 'book'),
        ],
      );
      await store.load();

      await store.submit('t1');
      await store.submit('t2');
      await store.verify('t1');
      await _pastDebounce();

      expect(backend.uploads, hasLength(1));
      final tasks =
          backend.uploads.single['data']['taskDays'][_today]['tasks'] as List;
      final statuses = {
        for (final row in tasks.cast<Map<String, dynamic>>())
          row['id']: row['status'],
      };
      expect(statuses, {'t1': 'verified', 't2': 'submitted'});
      store.dispose();
    });

    test('does not re-upload an unchanged export', () async {
      final backend = FakeBackend();
      final store = buildStore(
        syncRepo: _linkedRepo(),
        apiFactory: backend.api,
        tasks: const [
          HabitTask(id: 't1', title: 'Прибрати', points: 3, icon: 'star'),
        ],
      );
      await store.load();

      await store.syncNow();
      expect(backend.uploads, hasLength(1));

      await store.syncNow();
      await store.syncNow();
      expect(backend.uploads, hasLength(1), reason: 'nothing changed');
      store.dispose();
    });

    test('unlink drops a pending upload', () async {
      final backend = FakeBackend();
      final store = buildStore(
        syncRepo: _linkedRepo(),
        apiFactory: backend.api,
        tasks: const [
          HabitTask(id: 't1', title: 'Прибрати', points: 3, icon: 'star'),
        ],
      );
      await store.load();

      await store.submit('t1');
      await store.unlinkDevice();
      await _pastDebounce();

      expect(backend.uploads, isEmpty);
      store.dispose();
    });

    test('a deep link waits for the child to confirm it', () async {
      final store = buildStore(syncRepo: InMemoryAxoSyncRepository());
      await store.load();
      store.offerConnect(
        AxoLinkRequest.tryParse(
          'axo://connect?code=ABCDEFGH&server=https%3A%2F%2Faxo.example.com',
        )!,
      );
      expect(store.pendingConnect?.code, 'ABCDEFGH');

      store.dismissConnect();

      expect(store.pendingConnect, isNull);
    });
  });

  group('immediate uploads', () {
    late FakeBackend backend;
    late HabitStore store;
    late DateTime clock;

    Future<void> link() async {
      clock = _now;
      backend = FakeBackend();
      store = buildStore(
        syncRepo: InMemoryAxoSyncRepository(),
        apiFactory: backend.api,
        now: () => clock,
      );
      await store.load();
      final ok = await store.connectDevice(
        AxoLinkRequest.tryParse('ABCD1234')!,
      );
      expect(ok, isTrue);
      backend.uploads.clear();
    }

    Map<String, dynamic> lastData() =>
        backend.uploads.last['data'] as Map<String, dynamic>;

    test('sends a finished game round right away', () async {
      await link();
      await store.tryAwardGamePlay('memory');
      await _pastDebounce();

      expect(backend.uploads, hasLength(1));
      final rounds =
          (lastData()['gamePlays'] as Map<String, dynamic>)['rounds'];
      expect((rounds as List).single, containsPair('gameId', 'memory'));
    });

    test('sends a good thing right away', () async {
      await link();
      await store.saveDayHighlight(_today, 'Прибрала кімнату');
      await _pastDebounce();

      expect(backend.uploads, hasLength(1));
      final highlights =
          (lastData()['history'] as Map<String, dynamic>)['highlights']
              as Map<String, dynamic>;
      expect(highlights[_today], 'Прибрала кімнату');
    });

    test('sends the timer when it starts and when it completes', () async {
      await link();
      await store.startTimer(
        duration: const Duration(minutes: 5),
        reason: 'Читання',
      );
      await _pastDebounce();
      expect(backend.uploads, hasLength(1));
      var timer = lastData()['timer'] as Map<String, dynamic>;
      expect((timer['active'] as Map)['status'], 'running');

      backend.uploads.clear();
      clock = _now.add(const Duration(minutes: 6));
      await store.completeTimer();
      await _pastDebounce();

      expect(backend.uploads, hasLength(1));
      timer = lastData()['timer'] as Map<String, dynamic>;
      final history = (timer['history'] as List).single as Map<String, dynamic>;
      expect(history['status'], 'completed');
      expect(history['reason'], 'Читання');
      expect(history['elapsedMillis'], 5 * 60 * 1000);
    });

    test('sends an abandoned timer right away', () async {
      await link();
      await store.startTimer(duration: const Duration(minutes: 5));
      await _pastDebounce();
      backend.uploads.clear();
      clock = _now.add(const Duration(minutes: 2));
      await store.abandonTimer();
      await _pastDebounce();

      expect(backend.uploads, hasLength(1));
      final timer = lastData()['timer'] as Map<String, dynamic>;
      final history = (timer['history'] as List).single as Map<String, dynamic>;
      expect(history['status'], 'abandoned');
    });

    test('does not upload the same state twice', () async {
      await link();
      await store.tryAwardGamePlay('memory');
      await _pastDebounce();
      expect(backend.uploads, hasLength(1));

      await store.saveDayHighlight(_today, '');
      await _pastDebounce();
      expect(backend.uploads, hasLength(1), reason: 'unchanged export');
    });
  });
  group('parent strikes', () {
    HabitStore buildLinked(FakeBackend backend, {int points = 0}) {
      return buildStore(
        syncRepo: InMemoryAxoSyncRepository(
          AxoSyncSnapshot(server: 'https://axo.example.com', deviceId: 'dev1'),
          'axo_test',
        ),
        apiFactory: backend.api,
        points: points,
      );
    }

    Map<String, dynamic> changesWith(List<Map<String, dynamic>> strikes) => {
      'serverTime': '2026-12-12T08:30:00Z',
      'tasks': <Object>[],
      'taskStatuses': <Object>[],
      'strikes': strikes,
    };

    test('applies a strike a parent gave in the parent app', () async {
      final backend = FakeBackend(
        changes: changesWith([
          {'id': 'cmd1', 'action': 'add', 'by': 'Тато'},
        ]),
      );
      final store = buildLinked(backend);
      await store.load();

      final ok = await store.syncNow();

      expect(ok, isTrue);
      expect(store.strikes, 1);
      expect(store.strikeDay, _today);
      expect(store.lastAppliedStrikes, 1);
      expect(backend.strikeAcks.single, ['cmd1']);
      final data = backend.uploads.last['data'] as Map<String, dynamic>;
      expect(data['strikes'], 1);
    });

    test('forgives the strikes when the parent clears them', () async {
      final backend = FakeBackend(
        changes: changesWith([
          {'id': 'cmd1', 'action': 'add'},
        ]),
      );
      final store = buildLinked(backend);
      await store.load();
      await store.syncNow();
      expect(store.strikes, 1);

      backend.changes = changesWith([
        {'id': 'cmd2', 'action': 'clear'},
      ]);
      await store.syncNow();

      expect(store.strikes, 0);
      expect(backend.strikeAcks.last, ['cmd2']);
    });

    test('does not apply the same strike twice when the ack is lost', () async {
      final backend = FakeBackend(
        changes: changesWith([
          {'id': 'cmd1', 'action': 'add'},
        ]),
      );
      final store = buildLinked(backend);
      await store.load();

      await store.syncNow();
      // The server hands the same command out again, as it would after a lost
      // ack; the phone remembers it already applied it.
      await store.syncNow();

      expect(store.strikes, 1);
      expect(store.lastAppliedStrikes, 0);
      expect(backend.strikeAcks, [
        ['cmd1'],
        ['cmd1'],
      ]);
    });

    test('the third strike costs the penalty points', () async {
      final backend = FakeBackend(
        changes: changesWith([
          {'id': 'cmd1', 'action': 'add'},
          {'id': 'cmd2', 'action': 'add'},
          {'id': 'cmd3', 'action': 'add'},
        ]),
      );
      final store = buildLinked(backend, points: 20);
      await store.load();

      await store.syncNow();

      expect(store.strikes, AppConfig.strikesToPenalty);
      expect(store.totalPoints, 20 - AppConfig.defaultPenaltyPoints);
      expect(store.lastAppliedStrikes, 3);
    });
  });
  group('parent points and goals', () {
    HabitStore buildLinked(
      FakeBackend backend, {
      int points = 0,
      List<RewardGoal> goals = const [],
      PointCommandsRepository? pointCommandsRepo,
    }) {
      return buildStore(
        syncRepo: InMemoryAxoSyncRepository(
          AxoSyncSnapshot(server: 'https://axo.example.com', deviceId: 'dev1'),
          'axo_test',
        ),
        apiFactory: backend.api,
        points: points,
        goals: goals,
        pointCommandsRepo: pointCommandsRepo,
      );
    }

    Map<String, dynamic> changesWith({
      List<Map<String, dynamic>> pointCommands = const [],
      List<Map<String, dynamic>> goals = const [],
    }) => {
      'serverTime': '2026-12-12T08:30:00Z',
      'tasks': <Object>[],
      'taskStatuses': <Object>[],
      'pointCommands': pointCommands,
      'goals': goals,
    };

    test('applies a parent award and retraction and acks them', () async {
      final backend = FakeBackend(
        changes: changesWith(
          pointCommands: [
            {'id': 'p1', 'delta': 5, 'title': 'Helped with dishes'},
            {'id': 'p2', 'delta': -2, 'title': 'Extra game round'},
          ],
        ),
      );
      final store = buildLinked(backend, points: 10);
      await store.load();

      final ok = await store.syncNow();

      expect(ok, isTrue);
      expect(store.totalPoints, 13);
      expect(store.lastAppliedPoints, 2);
      expect(backend.pointAcks.single, ['p1', 'p2']);
      final data = backend.uploads.last['data'] as Map<String, dynamic>;
      expect(data['points'], 13);
    });

    test('clamps a parent retraction at zero', () async {
      final backend = FakeBackend(
        changes: changesWith(
          pointCommands: [
            {'id': 'p1', 'delta': -5, 'title': 'Too many treats'},
          ],
        ),
      );
      final store = buildLinked(backend, points: 2);
      await store.load();

      await store.syncNow();

      expect(store.totalPoints, 0);
      expect(store.lastAppliedPoints, 1);
    });

    test('does not apply a point command twice when the ack is lost', () async {
      final backend = FakeBackend(
        changes: changesWith(
          pointCommands: [
            {'id': 'p1', 'delta': 5, 'title': 'Bonus'},
          ],
        ),
      );
      final store = buildLinked(backend, points: 10);
      await store.load();

      await store.syncNow();
      await store.syncNow();

      expect(store.totalPoints, 15);
      expect(store.lastAppliedPoints, 0);
      expect(backend.pointAcks, [
        ['p1'],
        ['p1'],
      ]);
    });

    test('remembers applied point commands across a reload', () async {
      final repo = InMemoryPointCommandsRepository();
      final backend = FakeBackend(
        changes: changesWith(
          pointCommands: [
            {'id': 'p1', 'delta': 5, 'title': 'Bonus'},
          ],
        ),
      );
      final first = buildLinked(backend, points: 10, pointCommandsRepo: repo);
      await first.load();
      await first.syncNow();

      final second = buildLinked(backend, points: 10, pointCommandsRepo: repo);
      await second.load();
      await second.syncNow();

      expect(first.totalPoints, 15);
      expect(second.totalPoints, 10, reason: 'the ledger pins the result');
      expect(backend.pointAcks, [
        ['p1'],
        ['p1'],
      ]);
    });

    test('applies parent-created, edited and archived goals', () async {
      final backend = FakeBackend(
        changes: changesWith(
          goals: [
            {
              'goalId': 'ice',
              'title': 'Ice cream',
              'cost': 60,
              'icon': 'gift',
              'archived': false,
            },
            {
              'goalId': 'park',
              'title': 'Park',
              'cost': 100,
              'icon': 'walk',
              'archived': false,
            },
            {
              'goalId': 'old',
              'title': 'Old goal',
              'cost': 10,
              'icon': 'star',
              'archived': true,
            },
          ],
        ),
      );
      final store = buildLinked(
        backend,
        goals: const [
          RewardGoal(
            id: 'ice',
            title: 'Ice',
            cost: 50,
            icon: 'gift',
            completedOn: '2026-12-01T10:00:00.000',
          ),
          RewardGoal(id: 'old', title: 'Old goal', cost: 10, icon: 'star'),
        ],
      );
      await store.load();

      final ok = await store.syncNow();

      expect(ok, isTrue);
      expect(store.lastAppliedGoals, 3);
      expect(store.goals.map((goal) => goal.id), ['ice', 'park']);
      final ice = store.goals.firstWhere((goal) => goal.id == 'ice');
      expect(ice.title, 'Ice cream');
      expect(ice.cost, 60);
      expect(ice.completedOn, '2026-12-01T10:00:00.000');
      final uploaded = backend.uploads.last['data']['goals'] as List;
      expect(uploaded.map((goal) => (goal as Map)['title']), [
        'Ice cream',
        'Park',
      ]);
      expect((uploaded.first as Map)['completedOn'], '2026-12-01');
    });

    test(
      'applies a goal marked redeemed by a parent and deducts its cost',
      () async {
        final backend = FakeBackend(
          changes: changesWith(
            goals: [
              {
                'goalId': 'ice',
                'title': 'Ice cream',
                'cost': 50,
                'icon': 'gift',
                'archived': false,
                'completedOn': '2026-12-12',
              },
            ],
            pointCommands: [
              {'id': 'g1', 'delta': -50, 'title': 'Ice cream', 'goalId': 'ice'},
            ],
          ),
        );
        final store = buildLinked(
          backend,
          points: 60,
          goals: const [
            RewardGoal(id: 'ice', title: 'Ice cream', cost: 50, icon: 'gift'),
          ],
        );
        await store.load();

        final ok = await store.syncNow();

        expect(ok, isTrue);
        expect(store.lastAppliedGoals, 1);
        final ice = store.goals.single;
        expect(ice.isCompleted, isTrue);
        expect(ice.completedOn, '2026-12-12');
        expect(store.totalPoints, 10);
        expect(store.lastAppliedPoints, 1);
        expect(backend.pointAcks.single, ['g1']);
        expect(store.activeGoals, isEmpty);
        final uploaded = backend.uploads.last['data']['goals'] as List;
        expect((uploaded.single as Map)['completedOn'], '2026-12-12');
        expect(backend.uploads.last['data']['points'], 10);
      },
    );

    test(
      'does not charge twice when the child already redeemed the goal',
      () async {
        final backend = FakeBackend(
          changes: changesWith(
            goals: [
              {
                'goalId': 'ice',
                'title': 'Ice cream',
                'cost': 50,
                'icon': 'gift',
                'archived': false,
                'completedOn': '2026-12-12',
              },
            ],
            pointCommands: [
              {'id': 'g1', 'delta': -50, 'title': 'Ice cream', 'goalId': 'ice'},
            ],
          ),
        );
        final store = buildLinked(
          backend,
          points: 10,
          goals: const [
            RewardGoal(
              id: 'ice',
              title: 'Ice cream',
              cost: 50,
              icon: 'gift',
              completedOn: '2026-12-01',
            ),
          ],
        );
        await store.load();

        final ok = await store.syncNow();

        expect(ok, isTrue);
        expect(store.totalPoints, 10);
        expect(store.goals.single.completedOn, '2026-12-01');
        expect(store.lastAppliedPoints, 1);
        expect(backend.pointAcks.single, ['g1']);
        expect(backend.uploads.last['data']['points'], 10);
      },
    );

    test("keeps the child's completion date when a parent redeems an already completed goal", () async {
      final backend = FakeBackend(
        changes: changesWith(
          goals: [
            {
              'goalId': 'ice',
              'title': 'Ice cream',
              'cost': 50,
              'icon': 'gift',
              'archived': false,
              'completedOn': '2026-12-12',
            },
          ],
        ),
      );
      final store = buildLinked(
        backend,
        goals: const [
          RewardGoal(
            id: 'ice',
            title: 'Ice cream',
            cost: 50,
            icon: 'gift',
            completedOn: '2026-12-01',
          ),
        ],
      );
      await store.load();

      await store.syncNow();

      expect(store.goals.single.completedOn, '2026-12-01');
    });
  });
  group('parent events', () {
    HabitStore buildLinked(
      FakeBackend backend, {
      ReminderScheduler? reminders,
      ParentEventsRepository? parentEventsRepo,
      Future<void> Function()? reloadStorage,
    }) {
      return buildStore(
        syncRepo: InMemoryAxoSyncRepository(
          AxoSyncSnapshot(server: 'https://axo.example.com', deviceId: 'dev1'),
          'axo_test',
        ),
        apiFactory: backend.api,
        reminders: reminders,
        parentEventsRepo: parentEventsRepo,
        reloadStorage: reloadStorage,
      );
    }

    Map<String, dynamic> changesWith(List<Map<String, dynamic>> events) => {
      'serverTime': '2026-12-12T08:30:00Z',
      'tasks': <Object>[],
      'taskStatuses': <Object>[],
      'events': events,
    };

    Map<String, dynamic> verifiedEvent() => {
      'id': 'evt1',
      'kind': 'task_verified',
      'data': {
        'taskId': 'sweep',
        'taskTitle': 'Полити квіти',
        'day': '2026-12-12',
        'points': 3,
      },
    };

    test('applies parent events, queues the banner and acks them', () async {
      final backend = FakeBackend(changes: changesWith([verifiedEvent()]));
      final store = buildLinked(backend);
      await store.load();

      final ok = await store.syncNow();

      expect(ok, isTrue);
      expect(store.lastAppliedEvents, 1);
      expect(store.pendingParentEvents.single.id, 'evt1');
      expect(store.pendingParentEvents.single.title, isNotEmpty);
      expect(store.seenParentEvents, ['evt1']);
      expect(backend.eventAcks.single, ['evt1']);
    });

    test(
      'does not surface the same event twice when the ack is lost',
      () async {
        final backend = FakeBackend(changes: changesWith([verifiedEvent()]));
        final store = buildLinked(backend);
        await store.load();

        await store.syncNow();
        // The server hands the event out again, as it would after a lost ack;
        // the ledger stops the second banner but still acks.
        await store.syncNow();

        expect(store.pendingParentEvents.length, 1);
        expect(store.lastAppliedEvents, 0);
        expect(backend.eventAcks, [
          ['evt1'],
          ['evt1'],
        ]);
      },
    );

    test('a foreground push shows an in-app banner', () async {
      final store = buildLinked(FakeBackend());
      await store.load();

      store.receiveParentEvent(
        ParentEvent(id: 'p1', kind: ParentEvent.kindStrikeAdded, by: 'Тато'),
      );

      expect(store.pendingParentEvents.single.kind, 'strike_added');
      expect(store.pendingParentEvents.single.body, contains('Тато'));
      store.dismissParentEvent(store.pendingParentEvents.single);
      expect(store.pendingParentEvents, isEmpty);
    });

    test(
      'a foreground push pulls the parent changes after the debounce',
      () async {
        final backend = FakeBackend();
        final store = buildLinked(backend);
        await store.load();
        final pullsBefore = backend.changeSince.length;

        store.receiveParentEvent(
          ParentEvent(id: 'p1', kind: ParentEvent.kindTaskVerified),
        );
        store.pullAfterParentEvent();

        // The snackbar shows immediately; the pull waits for the debounce.
        expect(store.pendingParentEvents, hasLength(1));
        expect(backend.changeSince.length, pullsBefore);

        await _pastDebounce();

        expect(backend.changeSince.length, greaterThan(pullsBefore));
        expect(store.pendingParentEvents, hasLength(1), reason: 'no duplicate');
        store.dispose();
      },
    );

    test('a burst of foreground pushes coalesces into one pull', () async {
      final backend = FakeBackend();
      final store = buildLinked(backend);
      await store.load();

      store.receiveParentEvent(
        ParentEvent(id: 'p1', kind: ParentEvent.kindTaskAdded),
      );
      store.pullAfterParentEvent();
      store.receiveParentEvent(
        ParentEvent(id: 'p2', kind: ParentEvent.kindTaskVerified),
      );
      store.pullAfterParentEvent();

      await _pastDebounce();

      expect(backend.changeSince, hasLength(1));
      expect(store.pendingParentEvents, hasLength(2));
      store.dispose();
    });

    test('an already-shown event from a push is ignored', () async {
      final store = buildLinked(FakeBackend());
      await store.load();

      store.receiveParentEvent(
        ParentEvent(id: 'p1', kind: ParentEvent.kindTaskAdded),
      );
      store.receiveParentEvent(
        ParentEvent(id: 'p1', kind: ParentEvent.kindTaskAdded),
      );

      expect(store.pendingParentEvents.length, 1);
    });

    test('a background push shows an OS notification, not a banner', () async {
      final reminders = InMemoryReminderScheduler();
      final store = buildLinked(FakeBackend(), reminders: reminders);
      await store.load();
      store.setAppForeground(false);

      store.receiveParentEvent(
        ParentEvent(
          id: 'p1',
          kind: ParentEvent.kindTaskVerified,
          taskTitle: 'Полити квіти',
          points: 3,
        ),
      );

      expect(store.pendingParentEvents, isEmpty);
      expect(reminders.shownNow.single.title, isNotEmpty);
      expect(reminders.shownNow.single.body, contains('Полити квіти'));
      expect(store.seenParentEvents, ['p1']);
    });

    test('a background push marks the next resume to pull', () async {
      final eventsRepo = InMemoryParentEventsRepository();
      final store = buildLinked(FakeBackend(), parentEventsRepo: eventsRepo);
      await store.load();
      store.setAppForeground(false);

      store.receiveParentEvent(
        ParentEvent(id: 'p1', kind: ParentEvent.kindTaskVerified),
      );

      expect(store.syncPendingOnResume, isTrue);
      expect(store.shouldSyncOnResume, isTrue);
      expect((await eventsRepo.load()).pendingResumeSync, isTrue);
    });

    test('a successful sync clears the pending resume sync', () async {
      final eventsRepo = InMemoryParentEventsRepository(
        const ParentEventsState(pendingResumeSync: true),
      );
      final store = buildLinked(FakeBackend(), parentEventsRepo: eventsRepo);
      await store.load();
      expect(store.syncPendingOnResume, isTrue);

      final ok = await store.syncNow();

      expect(ok, isTrue);
      expect(store.syncPendingOnResume, isFalse);
      expect((await eventsRepo.load()).pendingResumeSync, isFalse);
    });

    test('a failed sync keeps the pending resume sync', () async {
      final eventsRepo = InMemoryParentEventsRepository(
        const ParentEventsState(pendingResumeSync: true),
      );
      final store = buildLinked(
        FakeBackend(changesStatus: 500),
        parentEventsRepo: eventsRepo,
      );
      await store.load();

      await store.syncNow();

      expect(store.syncFailure, isNotNull);
      expect(store.syncPendingOnResume, isTrue);
      expect((await eventsRepo.load()).pendingResumeSync, isTrue);
    });

    test(
      'a resume re-reads a flag the background isolate wrote after load',
      () async {
        final eventsRepo = InMemoryParentEventsRepository();
        final store = buildStore(
          syncRepo: InMemoryAxoSyncRepository(
            AxoSyncSnapshot(
              server: 'https://axo.example.com',
              deviceId: 'dev1',
              lastSyncedAt: _now.subtract(const Duration(minutes: 1)),
            ),
            'axo_test',
          ),
          apiFactory: FakeBackend().api,
          parentEventsRepo: eventsRepo,
        );
        await store.load();
        expect(store.syncIsFresh, isTrue);
        expect(store.shouldSyncOnResume, isFalse);

        // The FCM background handler (a separate isolate) saves the flag to
        // the same prefs-backed ledger while the app is closed. The store's
        // in-memory copy is stale, so the resume refresh must pick it up.
        eventsRepo.state = const ParentEventsState(pendingResumeSync: true);

        await store.refreshParentEventsFromStorage();

        expect(store.syncPendingOnResume, isTrue);
        expect(store.shouldSyncOnResume, isTrue);
      },
    );

    test(
      'a resume refresh reloads storage before re-reading the ledger',
      () async {
        var reloaded = false;
        final store = buildLinked(
          FakeBackend(),
          parentEventsRepo: InMemoryParentEventsRepository(
            const ParentEventsState(pendingResumeSync: true),
          ),
          reloadStorage: () async => reloaded = true,
        );
        await store.load();

        await store.refreshParentEventsFromStorage();

        expect(reloaded, isTrue);
        expect(store.syncPendingOnResume, isTrue);
      },
    );

    test(
      'a resume pulls right away only for a stale or notified sync',
      () async {
        HabitStore storeWith({
          DateTime? lastSyncedAt,
          ParentEventsRepository? parentEventsRepo,
        }) {
          return buildStore(
            syncRepo: InMemoryAxoSyncRepository(
              AxoSyncSnapshot(
                server: 'https://axo.example.com',
                deviceId: 'dev1',
                lastSyncedAt: lastSyncedAt,
              ),
              'axo_test',
            ),
            parentEventsRepo: parentEventsRepo,
          );
        }

        // A fresh link with nothing notified does not need a resume pull.
        final quiet = storeWith(
          lastSyncedAt: _now.subtract(const Duration(minutes: 1)),
        );
        await quiet.load();
        expect(quiet.syncIsFresh, isTrue);
        expect(quiet.shouldSyncOnResume, isFalse);

        // An old sync pulls on resume even without a notification.
        final stale = storeWith(
          lastSyncedAt: _now.subtract(const Duration(hours: 1)),
        );
        await stale.load();
        expect(stale.syncIsFresh, isFalse);
        expect(stale.shouldSyncOnResume, isTrue);

        // A fresh link still pulls when a background push asked for it.
        final notified = storeWith(
          lastSyncedAt: _now.subtract(const Duration(minutes: 1)),
          parentEventsRepo: InMemoryParentEventsRepository(
            const ParentEventsState(pendingResumeSync: true),
          ),
        );
        await notified.load();
        expect(notified.syncIsFresh, isTrue);
        expect(notified.shouldSyncOnResume, isTrue);
      },
    );

    test('a push after the parent unlinked the phone is dropped', () async {
      final reminders = InMemoryReminderScheduler();
      final store = buildLinked(FakeBackend(), reminders: reminders);
      await store.load();

      await store.unlinkDevice();

      // Even though the linked snapshot is clear, a push already in flight
      // must not surface after the link is gone.
      store.receiveParentEvent(
        ParentEvent(id: 'p1', kind: ParentEvent.kindTaskAdded),
      );

      expect(store.pendingParentEvents, isEmpty);
      expect(reminders.shownNow, isEmpty);
      expect(store.seenParentEvents, isEmpty);
    });

    test('a push after a server revoke is dropped', () async {
      final store = buildLinked(FakeBackend());
      await store.load();

      // The server refused this phone's last sync, so the link is revoked.
      store.syncFailure = AxoSyncFailure.unauthorized;

      store.receiveParentEvent(
        ParentEvent(id: 'p1', kind: ParentEvent.kindTaskAdded),
      );

      expect(store.pendingParentEvents, isEmpty);
      expect(store.seenParentEvents, isEmpty);
    });

    test('registerPushToken sends the FCM token to the backend', () async {
      final backend = FakeBackend();
      final store = buildLinked(backend);
      await store.load();

      await store.registerPushToken('fcm-token-123');

      expect(backend.pushRegistrations.single['token'], 'fcm-token-123');
      expect(backend.pushRegistrations.single['platform'], 'android');
    });

    test('registerPushToken stays quiet when nothing is linked', () async {
      final backend = FakeBackend();
      final store = buildLinked(backend);
      await store.load();
      store.unlinkDevice();

      await store.registerPushToken('fcm-token-123');

      expect(backend.pushRegistrations, isEmpty);
    });

    test('registerPushToken reports a failed registration', () async {
      final backend = FakeBackend()..pushStatus = 503;
      final store = buildLinked(backend);
      await store.load();

      final ok = await store.registerPushToken('fcm-token-123');

      expect(ok, isFalse);
      expect(backend.pushRegistrations, isEmpty);
    });

    test('parses and renders point and goal events', () {
      final added = ParentEvent.fromPushData({
        'app': 'axo',
        'event': 'evt-point',
        'kind': ParentEvent.kindPointsAdded,
        'title': 'Helped with dishes',
        'points': '5',
        'by': 'Тато',
      });
      expect(added.taskTitle, 'Helped with dishes');
      expect(added.points, 5);
      expect(added.title, isNotEmpty);
      expect(added.body, contains('Helped with dishes'));
      expect(added.body, contains('+5'));

      final removed = ParentEvent.fromJson({
        'id': 'evt-remove',
        'kind': ParentEvent.kindPointsRemoved,
        'data': {'title': 'Extra game round', 'points': -3},
      });
      expect(removed.points, -3);
      expect(removed.body, contains('Extra game round'));
      expect(removed.body, contains('-3'));

      final goal = ParentEvent.fromPushData({
        'app': 'axo',
        'event': 'evt-goal',
        'kind': ParentEvent.kindGoalAdded,
        'title': 'Ice cream',
        'cost': '50',
      });
      expect(goal.cost, 50);
      expect(goal.body, contains('Ice cream'));
      expect(goal.body, contains('50'));

      final redeemed = ParentEvent.fromPushData({
        'app': 'axo',
        'event': 'evt-redeemed',
        'kind': ParentEvent.kindGoalRedeemed,
        'title': 'Ice cream',
        'completedOn': '2026-12-12',
      });
      expect(redeemed.title, isNotEmpty);
      expect(redeemed.body, contains('Ice cream'));
    });

    test('parses an FCM data payload, whose values are all strings', () {
      final event = ParentEvent.fromPushData({
        'app': 'axo',
        'event': 'evt9',
        'kind': ParentEvent.kindTaskVerified,
        'taskId': 'sweep',
        'taskTitle': 'Полити квіти',
        'day': '2026-12-12',
        'points': '3',
        'optional': 'false',
      });
      expect(event.id, 'evt9');
      expect(event.kind, ParentEvent.kindTaskVerified);
      expect(event.points, 3);
      expect(event.taskTitle, 'Полити квіти');
      expect(event.optional, isFalse);
      expect(event.body, contains('3'));
    });
  });
  group('days verified by a parent', () {
    const yesterday = '2026-12-11';

    HabitStore buildStoreWithPastDay(FakeBackend backend) {
      return buildStore(
        syncRepo: InMemoryAxoSyncRepository(
          AxoSyncSnapshot(server: 'https://axo.example.com', deviceId: 'dev1'),
          'axo_test',
        ),
        apiFactory: backend.api,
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
    }

    FakeBackend backendWith(List<Map<String, dynamic>> statuses) => FakeBackend(
      changes: {
        'serverTime': '2026-12-12T08:30:00Z',
        'tasks': <Object>[],
        'taskStatuses': statuses,
      },
    );

    test(
      'a fully verified earlier day awards its bonus and asks for a dialog',
      () async {
        final backend = backendWith([
          {'taskId': 'mon-1', 'day': yesterday, 'status': 'verified'},
          {'taskId': 'mon-2', 'day': yesterday, 'status': 'verified'},
        ]);
        final store = buildStoreWithPastDay(backend);
        await store.load();

        await store.syncNow();

        expect(
          store.tasksOn(yesterday).every((task) => task.isVerified),
          isTrue,
        );
        final bonus = store.pendingDayBonuses.single;
        expect(bonus.day, yesterday);
        // Base bonus plus the one-day streak the verified day itself starts.
        expect(
          bonus.points,
          AppConfig.defaultCompletionBonusPoints + AppConfig.streakBonusPerDay,
        );
        expect(bonus.streakPoints, AppConfig.streakBonusPerDay);
        expect(store.totalPoints, 5 + bonus.points);
      },
    );

    test('queues one dialog per day, oldest first', () async {
      const earlier = '2026-12-10';
      final backend = FakeBackend(
        changes: {
          'serverTime': '2026-12-12T08:30:00Z',
          'tasks': <Object>[],
          'taskStatuses': [
            {'taskId': 'wed-1', 'day': earlier, 'status': 'verified'},
            {'taskId': 'thu-1', 'day': yesterday, 'status': 'verified'},
          ],
        },
      );
      final store = buildStore(
        syncRepo: InMemoryAxoSyncRepository(
          AxoSyncSnapshot(server: 'https://axo.example.com', deviceId: 'dev1'),
          'axo_test',
        ),
        apiFactory: backend.api,
        days: {
          earlier: const TaskSnapshot(
            day: earlier,
            tasks: [
              HabitTask(
                id: 'wed-1',
                title: 'Прибрати стіл',
                points: 2,
                icon: 'star',
                status: TaskStatus.submitted,
              ),
            ],
          ),
          yesterday: const TaskSnapshot(
            day: yesterday,
            tasks: [
              HabitTask(
                id: 'thu-1',
                title: 'Полити квіти',
                points: 2,
                icon: 'star',
                status: TaskStatus.submitted,
              ),
            ],
          ),
        },
      );
      await store.load();

      await store.syncNow();

      expect(store.pendingDayBonuses.map((bonus) => bonus.day), [
        earlier,
        yesterday,
      ]);
    });

    test('a day with one task still waiting gets no dialog', () async {
      final backend = backendWith([
        {'taskId': 'mon-1', 'day': yesterday, 'status': 'verified'},
      ]);
      final store = buildStoreWithPastDay(backend);
      await store.load();

      await store.syncNow();

      expect(store.pendingDayBonuses, isEmpty);
      expect(store.totalPoints, 3);
    });

    test('a second refresh does not award or ask again', () async {
      final backend = backendWith([
        {'taskId': 'mon-1', 'day': yesterday, 'status': 'verified'},
        {'taskId': 'mon-2', 'day': yesterday, 'status': 'verified'},
      ]);
      final store = buildStoreWithPastDay(backend);
      await store.load();
      await store.syncNow();
      final points = store.totalPoints;
      store.dismissDayBonus(store.pendingDayBonuses.single);
      expect(store.pendingDayBonuses, isEmpty);

      await store.syncNow();

      expect(store.pendingDayBonuses, isEmpty);
      expect(store.totalPoints, points);
    });

    test('dismissing the dialog keeps the points it announced', () async {
      final backend = backendWith([
        {'taskId': 'mon-1', 'day': yesterday, 'status': 'verified'},
        {'taskId': 'mon-2', 'day': yesterday, 'status': 'verified'},
      ]);
      final store = buildStoreWithPastDay(backend);
      await store.load();
      await store.syncNow();
      final points = store.totalPoints;

      store.dismissDayBonus(store.pendingDayBonuses.single);

      expect(store.pendingDayBonuses, isEmpty);
      expect(store.totalPoints, points);
    });
  });

  group('sync merge keeps the highest state', () {
    FakeBackend statusBackend(List<Map<String, dynamic>> statuses) =>
        FakeBackend(
          changes: {
            'serverTime': '2026-12-12T08:30:00Z',
            'tasks': <Object>[],
            'taskStatuses': statuses,
          },
        );

    test(
      'a parent sending a task back does not lower a completed task',
      () async {
        final backend = statusBackend([
          {'taskId': 't1', 'day': _today, 'status': 'pending'},
        ]);
        final store = buildStore(
          syncRepo: _linkedRepo(),
          apiFactory: backend.api,
          tasks: const [
            HabitTask(
              id: 't1',
              title: 'Прибрати',
              points: 3,
              icon: 'star',
              status: TaskStatus.submitted,
            ),
          ],
        );
        await store.load();
        final points = store.totalPoints;

        final ok = await store.syncNow();

        expect(ok, isTrue);
        expect(store.tasks.single.status, TaskStatus.submitted);
        expect(store.totalPoints, points);
        expect(store.lastAppliedStatuses, 0);
        store.dispose();
      },
    );

    test('a child undo survives the phone\'s own old completion', () async {
      final backend = statusBackend([
        {
          'taskId': 't1',
          'day': _today,
          'status': 'submitted',
          'updatedBy': 'kid',
        },
      ]);
      final store = buildStore(
        syncRepo: _linkedRepo(),
        apiFactory: backend.api,
        tasks: const [
          HabitTask(
            id: 't1',
            title: 'Прибрати',
            points: 3,
            icon: 'star',
            status: TaskStatus.submitted,
          ),
        ],
      );
      await store.load();
      await store.unsubmit('t1');

      final ok = await store.syncNow();

      expect(ok, isTrue);
      expect(store.tasks.single.status, TaskStatus.pending);
      expect(store.lastAppliedStatuses, 0);
      store.dispose();
    });

    test('a parent verification still raises a task sent back', () async {
      final backend = statusBackend([
        {
          'taskId': 't1',
          'day': _today,
          'status': 'verified',
          'updatedBy': 'parent',
        },
      ]);
      final store = buildStore(
        syncRepo: _linkedRepo(),
        apiFactory: backend.api,
        tasks: const [
          HabitTask(
            id: 't1',
            title: 'Прибрати',
            points: 3,
            icon: 'star',
            status: TaskStatus.submitted,
          ),
          HabitTask(id: 't2', title: 'Полити квіти', points: 2, icon: 'star'),
        ],
      );
      await store.load();
      await store.unsubmit('t1');

      await store.syncNow();

      final task = store.tasks.firstWhere((task) => task.id == 't1');
      expect(task.status, TaskStatus.verified);
      expect(store.totalPoints, 3, reason: 'the day is not complete yet');
      expect(store.lastAppliedStatuses, 1);
      store.dispose();
    });

    test('a stale completion does not undo a verification', () async {
      final backend = statusBackend([
        {'taskId': 't1', 'day': _today, 'status': 'submitted'},
      ]);
      final store = buildStore(
        syncRepo: _linkedRepo(),
        apiFactory: backend.api,
        points: 7,
        tasks: const [
          HabitTask(
            id: 't1',
            title: 'Прибрати',
            points: 7,
            icon: 'star',
            status: TaskStatus.verified,
          ),
        ],
      );
      await store.load();

      await store.syncNow();

      expect(store.tasks.single.status, TaskStatus.verified);
      expect(store.totalPoints, 7);
      expect(store.lastAppliedStatuses, 0);
      store.dispose();
    });

    test('a parent completing a task raises it, in their own words', () async {
      final backend = statusBackend([
        {'taskId': 't1', 'day': _today, 'status': 'completed'},
      ]);
      final store = buildStore(
        syncRepo: _linkedRepo(),
        apiFactory: backend.api,
        tasks: const [
          HabitTask(id: 't1', title: 'Прибрати', points: 3, icon: 'star'),
        ],
      );
      await store.load();

      await store.syncNow();

      expect(store.tasks.single.status, TaskStatus.submitted);
      expect(store.totalPoints, 0, reason: 'points wait for a verification');
      expect(store.lastAppliedStatuses, 1);
      store.dispose();
    });

    test('a sync holds off another while it is in flight', () async {
      final backend = FakeBackend()..holdChanges = Completer<void>();
      final store = buildStore(
        syncRepo: _linkedRepo(),
        apiFactory: backend.api,
      );
      await store.load();
      expect(store.syncing, isFalse);

      final sync = store.syncNow();
      await Future<void>.delayed(Duration.zero);
      expect(store.syncing, isTrue);

      backend.holdChanges!.complete();
      expect(await sync, isTrue);
      expect(store.syncing, isFalse);
      store.dispose();
    });
  });
}

AxoSyncRepository _linkedRepo() => InMemoryAxoSyncRepository(
  const AxoSyncSnapshot(server: 'https://axo.example.com', deviceId: 'dev1'),
  'axo_test',
);

/// Waits past the upload debounce plus a little slack.
Future<void> _pastDebounce() =>
    Future<void>.delayed(HabitStore.defaultSyncDebounce * 2);
