import 'package:axo_parent/api/axo_api.dart';
import 'package:axo_parent/models.dart';
import 'package:axo_parent/util/dates.dart';

/// An in-memory backend so widget tests never touch the network.
class FakeAxoApi implements AxoApi {
  FakeAxoApi({
    this.family = const Family(id: 'fam1', name: 'The Smiths'),
    this.devices = const [],
    this.states = const {},
    this.tasks = const {},
    this.statuses = const {},
    this.days = const {},
    this.plays = const {},
    this.timers = const {},
    this.strikeCommands = const {},
    this.strikesMissing = false,
    this.signInError,
  });

  Family? family;
  List<ChildDevice> devices;
  Map<String, DeviceState> states;
  Map<String, List<AxoTask>> tasks;
  Map<String, List<TaskStatusRow>> statuses;
  Map<String, List<DayRecord>> days;
  Map<String, List<GamePlay>> plays;
  Map<String, List<TimerSession>> timers;
  Map<String, List<StrikeCommand>> strikeCommands;

  /// Pretends the deployed backend has no `strike_commands` collection.
  bool strikesMissing;
  String? signInError;

  /// Commands queued during a test, newest first.
  final Map<String, List<StrikeCommand>> _ownCommands = {};

  /// Every strike a parent asked for, in order.
  final List<({String deviceId, StrikeAction action})> strikeRequests = [];

  String? linkedDeviceId;
  LinkCode nextLinkCode = const LinkCode(id: 'lc1', code: '123456', url: '');
  LinkCode? polledLinkCode;
  int linkPollCount = 0;
  bool linkDeleted = false;

  final List<String> signedInEmails = [];
  final List<({String deviceId, TaskStatusRow row, TaskStatus status})>
  createdStatuses = [];
  final List<({String recordId, TaskStatus status})> updatedStatuses = [];
  final List<({String deviceId, String taskId, TaskDraft draft})> createdTasks =
      [];
  final List<({String recordId, TaskDraft draft})> updatedTasks = [];
  final List<String> archivedTaskIds = [];
  bool signedOut = false;

  @override
  bool isSignedIn = false;

  /// The email the last sign-in used; shows up as the strike `by` name.
  String? accountEmail;

  String get today => dayKey(DateTime.now());

  @override
  Future<Family?> fetchFamily() async => family;

  @override
  Future<void> signIn({required String email, required String password}) async {
    if (signInError != null) throw AxoApiException(signInError!);
    if (password.length < 6) {
      throw const AxoApiException('Wrong email or password.');
    }
    signedInEmails.add(email);
    accountEmail = email;
    isSignedIn = true;
  }

  @override
  Future<void> signOut() async {
    signedOut = true;
    isSignedIn = false;
  }

  @override
  Future<List<ChildDevice>> fetchDevices() async => devices;

  /// Names the fake hands out for a rename, and the last call received.
  String? renamedTo;
  String? renamedDeviceId;

  @override
  Future<ChildDevice> renameDevice({
    required String deviceId,
    required String name,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw const AxoApiException('Enter a name.');
    renamedDeviceId = deviceId;
    renamedTo = trimmed;
    final device = devices.firstWhere(
      (device) => device.id == deviceId,
      orElse: () => ChildDevice(id: deviceId, name: trimmed),
    );
    final renamed = device.copyWith(name: trimmed);
    devices = [
      for (final existing in devices)
        if (existing.id == deviceId) renamed else existing,
    ];
    return renamed;
  }

  /// Every child a test unlinked, in order.
  final List<String> unlinkedDeviceIds = [];

  /// Set to make the next unlink fail the way the server would.
  Object? unlinkError;

  @override
  Future<ChildDevice> unlinkDevice(String deviceId) async {
    if (unlinkError != null) throw unlinkError!;
    unlinkedDeviceIds.add(deviceId);
    final at = DateTime.utc(2026, 12, 12, 20, 30);
    final device = devices.firstWhere(
      (device) => device.id == deviceId,
      orElse: () => ChildDevice(id: deviceId, name: 'Axo'),
    );
    final unlinked = device.copyWith(unlinkedAt: at);
    devices = [
      for (final existing in devices)
        if (existing.id == deviceId) unlinked else existing,
    ];
    return unlinked;
  }

  @override
  Future<DeviceState?> fetchDeviceState(String deviceId) async =>
      states[deviceId];

  @override
  Future<List<AxoTask>> fetchTasks(String deviceId) async =>
      tasks[deviceId] ?? const [];

  @override
  Future<List<TaskStatusRow>> fetchStatuses(
    String deviceId,
    String day,
  ) async => [
    for (final row in statuses[deviceId] ?? const <TaskStatusRow>[])
      if (row.day == day) row,
  ];

  @override
  Future<DayRecord?> fetchDay(String deviceId, String day) async {
    final rows = days[deviceId] ?? const [];
    for (final row in rows) {
      if (row.day == day) return row;
    }
    return null;
  }

  @override
  Future<List<DayRecord>> fetchDays(String deviceId, {int? limit}) async {
    final all = days[deviceId] ?? const <DayRecord>[];
    return limit == null ? all : all.take(limit).toList();
  }

  @override
  Future<List<GamePlay>> fetchGamePlays(
    String deviceId, {
    int limit = 100,
  }) async => (plays[deviceId] ?? const []).take(limit).toList();

  @override
  Future<List<TimerSession>> fetchTimerSessions(
    String deviceId, {
    int limit = 50,
  }) async => (timers[deviceId] ?? const []).take(limit).toList();

  @override
  Future<List<StrikeCommand>> fetchStrikeCommands(
    String deviceId, {
    int limit = 20,
  }) async {
    if (strikesMissing) {
      throw const AxoApiException(
        'Not found on the Axo server.',
        statusCode: 404,
      );
    }
    return (_ownCommands[deviceId] ?? strikeCommands[deviceId] ?? const [])
        .take(limit)
        .toList();
  }

  @override
  Future<StrikeCommand> giveStrike(String deviceId) async =>
      _queueStrike(deviceId, StrikeAction.add);

  @override
  Future<StrikeCommand> forgiveStrikes(String deviceId) async =>
      _queueStrike(deviceId, StrikeAction.clear);

  StrikeCommand _queueStrike(String deviceId, StrikeAction action) {
    strikeRequests.add((deviceId: deviceId, action: action));
    final command = StrikeCommand(
      id: 'cmd-${strikeRequests.length}',
      action: action,
      by: accountEmail,
      createdAt: DateTime.now(),
    );
    _ownCommands[deviceId] = [
      command,
      ...(_ownCommands[deviceId] ?? strikeCommands[deviceId] ?? const []),
    ];
    return command;
  }

  @override
  Future<LinkCode> createLinkCode() async => nextLinkCode;

  @override
  Future<LinkCode?> fetchLinkCode(String id) async {
    linkPollCount++;
    return polledLinkCode;
  }

  @override
  Future<void> deleteLinkCode(String id) async {
    linkDeleted = true;
  }

  @override
  Future<AxoTask> createTask({
    required String deviceId,
    required String taskId,
    required TaskDraft draft,
  }) async {
    createdTasks.add((deviceId: deviceId, taskId: taskId, draft: draft));
    return AxoTask(
      recordId: 'task-rec-$taskId',
      taskId: taskId,
      title: draft.title,
      points: draft.points,
      icon: draft.icon,
      optional: draft.optional,
      weekdays: draft.weekdays,
      todayOnly: draft.todayOnly,
      day: draft.day,
      source: 'parent',
    );
  }

  @override
  Future<AxoTask> updateTask({
    required String recordId,
    required String deviceId,
    required TaskDraft draft,
  }) async {
    updatedTasks.add((recordId: recordId, draft: draft));
    return AxoTask(
      recordId: recordId,
      taskId: 'task-$recordId',
      title: draft.title,
      points: draft.points,
      icon: draft.icon,
      optional: draft.optional,
      weekdays: draft.weekdays,
    );
  }

  @override
  Future<void> archiveTask(String recordId) async {
    archivedTaskIds.add(recordId);
  }

  @override
  Future<TaskStatusRow> createStatus({
    required String deviceId,
    required TaskStatusRow row,
    required TaskStatus status,
  }) async {
    createdStatuses.add((deviceId: deviceId, row: row, status: status));
    final saved = TaskStatusRow(
      recordId: 'status-${row.taskId}',
      taskId: row.taskId,
      day: row.day,
      status: status,
      title: row.title,
      points: row.points,
      icon: row.icon,
      optional: row.optional,
      updatedBy: 'parent',
    );
    statuses = {
      ...statuses,
      deviceId: [...?statuses[deviceId], saved],
    };
    return saved;
  }

  @override
  Future<TaskStatusRow> updateStatus({
    required String recordId,
    required TaskStatus status,
  }) async {
    updatedStatuses.add((recordId: recordId, status: status));
    return TaskStatusRow(
      recordId: recordId,
      taskId: 'task-$recordId',
      day: today,
      status: status,
      updatedBy: 'parent',
    );
  }
}
