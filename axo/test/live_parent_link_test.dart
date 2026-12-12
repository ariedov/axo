// End-to-end check of the parent link against a running backend. Skipped
// unless the three environment variables are set, e.g.
//
//   AXO_LIVE_SERVER=http://127.0.0.1:8097 \
//   AXO_LIVE_CODE=ABCDEFGHJKLM \
//   AXO_LIVE_PARENT_TOKEN=<users auth token> \
//   flutter test test/live_parent_link_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:app/data/axo_link_request.dart';
import 'package:app/data/axo_sync_repository.dart';
import 'package:app/data/day_history_repository.dart';
import 'package:app/data/game_plays.dart';
import 'package:app/data/goal_repository.dart';
import 'package:app/data/models.dart';
import 'package:app/data/parent_auth.dart';
import 'package:app/data/points_repository.dart';
import 'package:app/data/task_repository.dart';
import 'package:app/data/today.dart';
import 'package:app/state/habit_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  final server = Platform.environment['AXO_LIVE_SERVER'];
  final code = Platform.environment['AXO_LIVE_CODE'];
  final parentToken = Platform.environment['AXO_LIVE_PARENT_TOKEN'];
  final configured =
      server != null &&
      code != null &&
      parentToken != null &&
      server.isNotEmpty;

  test(
    'live parent link: claim, upload, verify, pull',
    () async {
      final now = DateTime.now();
      final base = Uri.parse(server!);
      final auth = {'Authorization': parentToken!};
      final client = http.Client();

      Future<Map<String, dynamic>> getJson(String path) async {
        final response = await client.get(base.resolve(path), headers: auth);
        expect(response.statusCode, 200, reason: response.body);
        return jsonDecode(utf8.decode(response.bodyBytes))
            as Map<String, dynamic>;
      }

      Future<Map<String, dynamic>> sendJson(
        String method,
        String path,
        Map<String, dynamic> body,
      ) async {
        final request = http.Request(method, base.resolve(path))
          ..headers.addAll({...auth, 'Content-Type': 'application/json'})
          ..body = jsonEncode(body);
        final response = await http.Response.fromStream(
          await client.send(request),
        );
        expect(response.statusCode, lessThan(300), reason: response.body);
        return jsonDecode(utf8.decode(response.bodyBytes))
            as Map<String, dynamic>;
      }

      final syncRepo = InMemoryAxoSyncRepository();
      final store = HabitStore(
        pointsRepo: InMemoryPointsRepository(7),
        taskRepo: InMemoryTaskRepository(
          TaskSnapshot(
            day: todayStamp(now),
            tasks: const [
              HabitTask(
                id: 'live-1',
                title: 'Почистити зуби',
                points: 4,
                icon: 'brush',
              ),
              HabitTask(
                id: 'live-2',
                title: 'Застелити ліжко',
                points: 2,
                icon: 'bed',
              ),
            ],
          ),
          now: () => now,
        ),
        parentAuth: InMemoryParentAuth('4826'),
        gamePlays: InMemoryGamePlaysRepository(),
        goalRepo: InMemoryGoalRepository(),
        historyRepo: InMemoryDayHistoryRepository(const DayHistory()),
        syncRepo: syncRepo,
        celebrateFor: Duration.zero,
        now: () => now,
      );
      await store.load();

      // 1. Claim the QR code from the running backend.
      final linked = await store.connectDevice(
        AxoLinkRequest(code: code!, server: base),
      );
      expect(linked, isTrue, reason: '${store.syncFailure}');
      expect(store.isLinked, isTrue);
      expect(syncRepo.token, isNotNull);

      // 2. The parent sees the child and its tasks.
      final devices = await getJson(
        '/api/collections/devices/records?perPage=50',
      );
      expect((devices['items'] as List), hasLength(1));
      final device = (devices['items'] as List).first as Map<String, dynamic>;
      expect(device['id'], syncRepo.snapshot.deviceId);

      final tasks = await getJson(
        '/api/collections/tasks/records?filter=${Uri.encodeQueryComponent('device="${device['id']}" && archived=false')}',
      );
      final taskIds = {
        for (final row in tasks['items'] as List) (row as Map)['taskId'],
      };
      expect(taskIds, containsAll(<String>['live-1', 'live-2']));

      // 3. Parent verifies a task; the child must pick it up and keep it.
      final today = todayStamp(now);
      final statuses = await getJson(
        '/api/collections/task_statuses/records?filter=${Uri.encodeQueryComponent('device="${device['id']}" && day="$today" && taskId="live-1"')}',
      );
      final statusRows = statuses['items'] as List;
      expect(statusRows, isNotEmpty, reason: 'upload should create a row');
      final statusId = (statusRows.first as Map)['id'];
      await sendJson(
        'PATCH',
        '/api/collections/task_statuses/records/$statusId',
        {'status': 'verified', 'updatedBy': 'parent'},
      );

      final synced = await store.syncNow();
      expect(synced, isTrue, reason: '${store.syncFailure}');
      final task = store.tasks.firstWhere((item) => item.id == 'live-1');
      expect(task.isVerified, isTrue);
      expect(store.totalPoints, 11);

      final afterUpload = await getJson(
        '/api/collections/task_statuses/records?filter=${Uri.encodeQueryComponent('device="${device['id']}" && day="$today" && taskId="live-1"')}',
      );
      expect(
        ((afterUpload['items'] as List).first as Map)['status'],
        'verified',
      );

      // 4. A task the parent created arrives on the phone.
      await sendJson('POST', '/api/collections/tasks/records', {
        'device': device['id'],
        'taskId': 'live-parent-1',
        'title': 'Полити квіти',
        'points': 6,
        'icon': 'star',
        'optional': true,
        'todayOnly': false,
        'weekdays': <int>[],
        'source': 'parent',
      });
      await store.syncNow();
      final created = store.tasks.where((item) => item.id == 'live-parent-1');
      expect(created, hasLength(1));
      expect(created.single.title, 'Полити квіти');
      expect(created.single.optional, isTrue);

      // 5. Remove it again.
      final parentTask =
          ((await getJson(
                        '/api/collections/tasks/records?filter=${Uri.encodeQueryComponent('device="${device['id']}" && taskId="live-parent-1"')}',
                      ))['items']
                      as List)
                  .first
              as Map<String, dynamic>;
      await sendJson(
        'PATCH',
        '/api/collections/tasks/records/${parentTask['id']}',
        {'archived': true},
      );
      await store.syncNow();
      expect(store.tasks.where((item) => item.id == 'live-parent-1'), isEmpty);

      client.close();
    },
    skip: configured
        ? false
        : 'set AXO_LIVE_SERVER, AXO_LIVE_CODE and AXO_LIVE_PARENT_TOKEN',
  );
}
