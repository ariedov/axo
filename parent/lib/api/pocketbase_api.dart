import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:pocketbase/pocketbase.dart';

import '../config.dart';
import '../models.dart';
import '../util/dates.dart';
import 'axo_api.dart';

/// Where the parent's session token is kept in the platform keystore.
const _authKey = 'pb_auth';

/// Creates the PocketBase-backed API, restoring a saved parent session.
Future<AxoApi> createPocketBaseApi({String server = axoServer}) async {
  // The session token lives in the platform keystore, not plain preferences:
  // this is the adult's account and it can administer a child, so it deserves
  // the same storage the kid app gives its device token.
  const storage = FlutterSecureStorage();
  final store = AsyncAuthStore(
    save: (data) async => storage.write(key: _authKey, value: data),
    initial: await storage.read(key: _authKey),
    clear: () async => storage.delete(key: _authKey),
  );
  return PocketBaseAxoApi(server: server, authStore: store);
}

/// The real Axo backend, through the PocketBase Dart SDK.
class PocketBaseAxoApi implements AxoApi {
  PocketBaseAxoApi({String server = axoServer, AsyncAuthStore? authStore}) {
    _pb = PocketBase(server, authStore: authStore);
  }

  late final PocketBase _pb;

  PocketBase get client => _pb;

  @override
  bool get isSignedIn => _pb.authStore.isValid && _pb.authStore.record != null;

  @override
  Future<void> signIn({required String email, required String password}) async {
    try {
      await _pb.collection('users').authWithPassword(email.trim(), password);
    } on ClientException catch (error) {
      if (error.statusCode == 400 || error.statusCode == 401) {
        throw const AxoApiException('Wrong email or password.');
      }
      throw AxoApiException(_message(error));
    } catch (error) {
      throw AxoApiException('Could not reach the Axo server ($error).');
    }
  }

  @override
  Future<void> signOut() async {
    _pb.authStore.clear();
  }

  @override
  Future<Family?> fetchFamily() async {
    final familyId = _pb.authStore.record?.get<String>('family') ?? '';
    if (familyId.isEmpty) return null;
    final record = await _guard(
      () => _pb.collection('families').getOne(familyId),
    );
    return Family.fromJson(record.data);
  }

  @override
  Future<List<ChildDevice>> fetchDevices() async {
    final records = await _guard(
      () => _pb.collection('devices').getFullList(sort: 'name'),
    );
    return [for (final record in records) ChildDevice.fromJson(record.data)];
  }

  @override
  Future<ChildDevice> renameDevice({
    required String deviceId,
    required String name,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw const AxoApiException('Enter a name.');
    final record = await _guard(
      () => _pb.collection('devices').update(deviceId, body: {'name': trimmed}),
    );
    return ChildDevice.fromJson(record.data);
  }

  @override
  Future<ChildDevice> unlinkDevice(String deviceId) async {
    await _guard(
      () => _pb.send(
        '/api/axo/link/revoke',
        method: 'POST',
        body: {'device': deviceId},
      ),
    );
    // The revoke reply is a summary; read the record so the screen keeps the
    // name, platform and last upload it was showing.
    final record = await _guard(
      () => _pb.collection('devices').getOne(deviceId),
    );
    return ChildDevice.fromJson(record.data);
  }

  @override
  Future<DeviceState?> fetchDeviceState(String deviceId) async {
    final records = await _guard(
      () => _pb
          .collection('device_state')
          .getList(perPage: 1, filter: _deviceFilter(deviceId)),
    );
    if (records.items.isEmpty) return null;
    return DeviceState.fromJson(records.items.first.data);
  }

  @override
  Future<List<AxoTask>> fetchTasks(String deviceId) async {
    final records = await _guard(
      () => _pb
          .collection('tasks')
          .getFullList(
            filter: '${_deviceFilter(deviceId)} && archived=false',
            sort: 'created',
          ),
    );
    return [for (final record in records) AxoTask.fromJson(record.data)];
  }

  @override
  Future<List<TaskStatusRow>> fetchStatuses(String deviceId, String day) async {
    final records = await _guard(
      () => _pb
          .collection('task_statuses')
          .getFullList(filter: '${_deviceFilter(deviceId)} && day="$day"'),
    );
    return [for (final record in records) TaskStatusRow.fromJson(record.data)];
  }

  @override
  Future<DayRecord?> fetchDay(String deviceId, String day) async {
    final records = await _guard(
      () => _pb
          .collection('days')
          .getList(
            perPage: 1,
            filter: '${_deviceFilter(deviceId)} && day="$day"',
          ),
    );
    if (records.items.isEmpty) return null;
    return DayRecord.fromJson(records.items.first.data);
  }

  @override
  Future<List<DayRecord>> fetchDays(String deviceId, {int? limit}) async {
    // getFullList pages through until the server has nothing left, so a child
    // with years of history is not cut off at the first page the way a fixed
    // perPage would be.
    final filter = _deviceFilter(deviceId);
    if (limit != null) {
      final records = await _guard(
        () => _pb
            .collection('days')
            .getList(perPage: limit, filter: filter, sort: '-day'),
      );
      return [
        for (final record in records.items) DayRecord.fromJson(record.data),
      ];
    }
    final records = await _guard(
      () => _pb.collection('days').getFullList(filter: filter, sort: '-day'),
    );
    return [for (final record in records) DayRecord.fromJson(record.data)];
  }

  @override
  Future<List<GamePlay>> fetchGamePlays(
    String deviceId, {
    int limit = 100,
  }) async {
    final records = await _guard(
      () => _pb
          .collection('game_plays')
          .getList(
            perPage: limit,
            filter: _deviceFilter(deviceId),
            sort: '-at',
          ),
    );
    return [for (final record in records.items) GamePlay.fromJson(record.data)];
  }

  @override
  Future<List<TimerSession>> fetchTimerSessions(
    String deviceId, {
    int limit = 50,
  }) async {
    final records = await _guard(
      () => _pb
          .collection('timer_sessions')
          .getList(
            perPage: limit,
            filter: _deviceFilter(deviceId),
            sort: '-startedAt',
          ),
    );
    return [
      for (final record in records.items) TimerSession.fromJson(record.data),
    ];
  }

  @override
  Future<List<StrikeCommand>> fetchStrikeCommands(
    String deviceId, {
    int limit = 20,
  }) async {
    final records = await _guard(
      () => _pb
          .collection('strike_commands')
          .getList(
            perPage: limit,
            filter: _deviceFilter(deviceId),
            sort: '-created',
          ),
    );
    return [
      for (final record in records.items) StrikeCommand.fromJson(record.data),
    ];
  }

  @override
  Future<StrikeCommand> giveStrike(String deviceId) =>
      _queueStrike(deviceId, StrikeAction.add);

  @override
  Future<StrikeCommand> forgiveStrikes(String deviceId) =>
      _queueStrike(deviceId, StrikeAction.clear);

  /// The phone is the only writer of `device_state`, so a parent only ever
  /// queues the instruction; `by` fills in from the signed-in account.
  Future<StrikeCommand> _queueStrike(
    String deviceId,
    StrikeAction action,
  ) async {
    final record = await _guard(
      () => _pb
          .collection('strike_commands')
          .create(body: {'device': deviceId, 'action': action.name}),
    );
    return StrikeCommand.fromJson(record.data);
  }

  @override
  Future<List<PointCommand>> fetchPointCommands(
    String deviceId, {
    int limit = 20,
  }) async {
    final records = await _guard(
      () => _pb
          .collection('point_commands')
          .getList(
            perPage: limit,
            filter: _deviceFilter(deviceId),
            sort: '-created',
          ),
    );
    return [
      for (final record in records.items) PointCommand.fromJson(record.data),
    ];
  }

  @override
  Future<PointCommand> adjustPoints({
    required String deviceId,
    required int delta,
    required String title,
  }) async {
    if (delta == 0) {
      throw const AxoApiException('Points amount must not be zero.');
    }
    final reason = title.trim();
    if (reason.isEmpty) {
      throw const AxoApiException('Say what the points are for.');
    }
    final record = await _guard(
      () => _pb
          .collection('point_commands')
          .create(body: {'device': deviceId, 'delta': delta, 'title': reason}),
    );
    return PointCommand.fromJson(record.data);
  }

  @override
  Future<List<AxoGoal>> fetchGoals(String deviceId) async {
    final records = await _guard(
      () => _pb
          .collection('goals')
          .getFullList(
            filter: '${_deviceFilter(deviceId)} && archived=false',
            sort: 'created',
          ),
    );
    return [for (final record in records) AxoGoal.fromJson(record.data)];
  }

  @override
  Future<AxoGoal> createGoal({
    required String deviceId,
    required String goalId,
    required GoalDraft draft,
  }) async {
    final record = await _guard(
      () => _pb
          .collection('goals')
          .create(
            body: {
              'device': deviceId,
              'goalId': goalId,
              'source': 'parent',
              'archived': false,
              ...draft.toJson(),
            },
          ),
    );
    return AxoGoal.fromJson(record.data);
  }

  @override
  Future<AxoGoal> updateGoal({
    required String recordId,
    required GoalDraft draft,
  }) async {
    final record = await _guard(
      () => _pb
          .collection('goals')
          .update(recordId, body: {'source': 'parent', ...draft.toJson()}),
    );
    return AxoGoal.fromJson(record.data);
  }

  @override
  Future<void> archiveGoal(String recordId) async {
    await _guard(
      () => _pb
          .collection('goals')
          .update(recordId, body: {'source': 'parent', 'archived': true}),
    );
  }

  @override
  Future<AxoGoal> markGoalRedeemed({required String recordId}) async {
    final record = await _guard(
      () => _pb
          .collection('goals')
          .update(
            recordId,
            body: {'source': 'parent', 'completedOn': dayKey(DateTime.now())},
          ),
    );
    return AxoGoal.fromJson(record.data);
  }

  @override
  Future<LinkCode> createLinkCode() async {
    final response = await _guard(
      () => _pb.send<Map<String, dynamic>>(
        '/api/axo/link/new',
        method: 'POST',
        body: const {},
      ),
    );
    return LinkCode(
      id: response['id']?.toString() ?? '',
      code: response['code']?.toString() ?? '',
      url: response['url']?.toString() ?? '',
      expiresAt: parseServerDate(response['expiresAt']),
    );
  }

  @override
  Future<LinkCode?> fetchLinkCode(String id) async {
    final record = await _guard(() => _pb.collection('link_codes').getOne(id));
    return LinkCode(
      id: record.id,
      code: record.get<String>('code'),
      url: '',
      expiresAt: parseServerDate(record.get<String>('expiresAt')),
      status: record.get<String>('status'),
      deviceId: record.get<String>('device'),
    );
  }

  @override
  Future<void> deleteLinkCode(String id) async {
    await _guard(() => _pb.collection('link_codes').delete(id));
  }

  @override
  Future<AxoTask> createTask({
    required String deviceId,
    required String taskId,
    required TaskDraft draft,
  }) async {
    final record = await _guard(
      () => _pb
          .collection('tasks')
          .create(
            body: {
              'device': deviceId,
              'taskId': taskId,
              'source': 'parent',
              'archived': false,
              ...draft.toJson(),
            },
          ),
    );
    return AxoTask.fromJson(record.data);
  }

  @override
  Future<AxoTask> updateTask({
    required String recordId,
    required String deviceId,
    required TaskDraft draft,
  }) async {
    final record = await _guard(
      () => _pb
          .collection('tasks')
          .update(
            recordId,
            // Every parent write takes ownership of the definition, so the
            // backend can tell a parent's edit apart from a kid upload and keep
            // it from being overwritten by a stale export.
            body: {'source': 'parent', ...draft.toJson()},
          ),
    );
    return AxoTask.fromJson(record.data);
  }

  @override
  Future<void> archiveTask(String recordId) async {
    await _guard(
      () => _pb.collection('tasks').update(recordId, body: {'archived': true}),
    );
  }

  @override
  Future<TaskStatusRow> createStatus({
    required String deviceId,
    required TaskStatusRow row,
    required TaskStatus status,
  }) async {
    final record = await _guard(
      () => _pb
          .collection('task_statuses')
          .create(
            body: {
              'device': deviceId,
              'day': row.day,
              'taskId': row.taskId,
              'status': status.name,
              'title': row.title,
              'points': row.points,
              'icon': row.icon,
              'optional': row.optional,
              'updatedBy': 'parent',
            },
          ),
    );
    return TaskStatusRow.fromJson(record.data);
  }

  @override
  Future<TaskStatusRow> updateStatus({
    required String recordId,
    required TaskStatus status,
  }) async {
    final record = await _guard(
      () => _pb
          .collection('task_statuses')
          .update(
            recordId,
            body: {'status': status.name, 'updatedBy': 'parent'},
          ),
    );
    return TaskStatusRow.fromJson(record.data);
  }

  String _deviceFilter(String deviceId) => 'device="$deviceId"';

  Future<T> _guard<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on ClientException catch (error) {
      throw AxoApiException(_message(error), statusCode: error.statusCode);
    } on AxoApiException {
      rethrow;
    } catch (error) {
      throw AxoApiException('Could not reach the Axo server ($error).');
    }
  }

  String _message(ClientException error) {
    final message = error.response['message'];
    if (message is String && message.isNotEmpty) {
      return 'Axo server: $message';
    }
    if (error.statusCode == 401 || error.statusCode == 403) {
      return 'Your session expired. Sign in again.';
    }
    if (error.statusCode == 404) return 'Not found on the Axo server.';
    return 'Axo server error (${error.statusCode}).';
  }
}
