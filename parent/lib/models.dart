import 'util/dates.dart';

/// The household a parent account belongs to.
///
/// Several parents share one family and see the same children; another
/// family's children are invisible to them on the server.
class Family {
  const Family({required this.id, required this.name});

  final String id;
  final String name;

  factory Family.fromJson(Map<String, dynamic> json) => Family(
    id: json['id']?.toString() ?? '',
    name: json['name']?.toString() ?? '',
  );
}

/// One child Axo instance linked to the signed-in parent.
class ChildDevice {
  const ChildDevice({
    required this.id,
    required this.name,
    this.platform = 'other',
    this.appVersion,
    this.lastUploadAt,
    this.unlinkedAt,
  });

  final String id;
  final String name;
  final String platform;
  final String? appVersion;
  final DateTime? lastUploadAt;

  /// When a parent unlinked this child; null while the link is live.
  ///
  /// The record and its history stay in the family either way — the phone just
  /// cannot send anything any more.
  final DateTime? unlinkedAt;

  bool get isUnlinked => unlinkedAt != null;

  factory ChildDevice.fromJson(Map<String, dynamic> json) => ChildDevice(
    id: json['id']?.toString() ?? '',
    name: json['name']?.toString() ?? 'Axo',
    platform: json['platform']?.toString() ?? 'other',
    appVersion: json['appVersion']?.toString(),
    lastUploadAt: parseServerDate(json['lastUploadAt']),
    unlinkedAt: parseServerDate(json['unlinkedAt']),
  );

  ChildDevice copyWith({String? name, DateTime? unlinkedAt}) => ChildDevice(
    id: id,
    name: name ?? this.name,
    platform: platform,
    appVersion: appVersion,
    lastUploadAt: lastUploadAt,
    unlinkedAt: unlinkedAt ?? this.unlinkedAt,
  );
}

/// Per-device settings and progress (`device_state`).
class DeviceState {
  const DeviceState({
    this.points = 0,
    this.axoBond,
    this.axoEnergy,
    this.strikes,
    this.strikeDay,
    this.penaltyPoints,
  });

  final int points;
  final int? axoBond;
  final int? axoEnergy;

  /// Strikes the child's phone currently holds (0 means none).
  final int? strikes;

  /// The `YYYY-MM-DD` day the last strike was given on.
  final String? strikeDay;

  /// Points a strike run costs the child, set on the phone.
  final int? penaltyPoints;

  factory DeviceState.fromJson(Map<String, dynamic> json) => DeviceState(
    points: _int(json['points']),
    axoBond: _nullableInt(json['axoBond']),
    axoEnergy: _nullableInt(json['axoEnergy']),
    strikes: _nullableInt(json['strikes']),
    strikeDay: _day(json['strikeDay']),
    penaltyPoints: _nullableInt(json['penaltyPoints']),
  );
}

/// A parent's instruction to the child's phone (`strike_commands`).
///
/// The phone stays the only writer of `device_state`, so a parent cannot set
/// the strike count directly: they queue a command and the phone applies it on
/// its next sync.
class StrikeCommand {
  const StrikeCommand({
    required this.id,
    required this.action,
    this.by,
    this.appliedAt,
    this.createdAt,
  });

  final String id;
  final StrikeAction action;

  /// The parent account that asked, as the server recorded it.
  final String? by;

  /// When the phone applied it; null while the command is still waiting.
  final DateTime? appliedAt;
  final DateTime? createdAt;

  bool get isPending => appliedAt == null;

  factory StrikeCommand.fromJson(Map<String, dynamic> json) => StrikeCommand(
    id: json['id']?.toString() ?? '',
    action: StrikeAction.parse(json['action']?.toString()),
    by: json['by']?.toString(),
    appliedAt: parseServerDate(json['appliedAt']),
    createdAt: parseServerDate(json['created']),
  );
}

/// A parent's point award or retraction queued for the child's phone
/// (`point_commands`). The phone applies the delta and acks it; the parent
/// never edits `device_state.points` directly.
class PointCommand {
  const PointCommand({
    required this.id,
    required this.delta,
    required this.title,
    this.by,
    this.appliedAt,
    this.createdAt,
  });

  final String id;

  /// Positive awards points, negative takes them away.
  final int delta;

  /// What the points were awarded or retracted for.
  final String title;
  final String? by;

  /// When the phone applied it; null while still waiting.
  final DateTime? appliedAt;
  final DateTime? createdAt;

  bool get isPending => appliedAt == null;
  bool get isAward => delta > 0;
  int get amount => delta.abs();

  factory PointCommand.fromJson(Map<String, dynamic> json) => PointCommand(
    id: json['id']?.toString() ?? '',
    delta: _int(json['delta']),
    title: json['title']?.toString() ?? '',
    by: json['by']?.toString(),
    appliedAt: parseServerDate(json['appliedAt']),
    createdAt: parseServerDate(json['created']),
  );
}

/// A goal saved in the child's app (`goals` collection).
class AxoGoal {
  const AxoGoal({
    required this.recordId,
    required this.goalId,
    required this.title,
    required this.cost,
    this.icon = 'star',
    this.completedOn,
    this.archived = false,
    this.source = 'kid',
  });

  /// Server record id (empty before the goal is created).
  final String recordId;
  final String goalId;
  final String title;
  final int cost;
  final String icon;

  /// `YYYY-MM-DD` when the child redeemed it, if they have.
  final String? completedOn;
  final bool archived;
  final String source;

  bool get isCompleted => completedOn != null && completedOn!.isNotEmpty;

  factory AxoGoal.fromJson(Map<String, dynamic> json) {
    final completedOn = (json['completedOn']?.toString() ?? '').trim();
    return AxoGoal(
      recordId: json['id']?.toString() ?? '',
      goalId: json['goalId']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      cost: _int(json['cost']),
      icon: json['icon']?.toString() ?? 'star',
      completedOn: completedOn.isEmpty ? null : completedOn,
      archived: json['archived'] == true,
      source: json['source']?.toString() ?? 'kid',
    );
  }
}

/// The values the parent can edit on a goal.
class GoalDraft {
  const GoalDraft({
    required this.title,
    required this.cost,
    this.icon = 'gift',
  });

  final String title;
  final int cost;
  final String icon;

  Map<String, dynamic> toJson() => {'title': title, 'cost': cost, 'icon': icon};
}

/// What a `strike_commands` row asks the phone to do.
enum StrikeAction {
  add,
  clear;

  static StrikeAction parse(String? raw) =>
      raw == 'clear' ? StrikeAction.clear : StrikeAction.add;
}

/// One habit/task (`tasks` collection).
class AxoTask {
  const AxoTask({
    required this.recordId,
    required this.taskId,
    required this.title,
    this.points = 0,
    this.icon = 'star',
    this.optional = false,
    this.todayOnly = false,
    this.weekdays = const [],
    this.day,
    this.archived = false,
    this.source = 'kid',
  });

  /// Server record id (empty for a task that has not been created yet).
  final String recordId;

  /// The kid app's own task id.
  final String taskId;
  final String title;
  final int points;
  final String icon;
  final bool optional;
  final bool todayOnly;

  /// Weekday numbers, 1 = Monday … 7 = Sunday. Empty means every day.
  final List<int> weekdays;

  /// `YYYY-MM-DD` for one-off (`todayOnly`) tasks.
  final String? day;
  final bool archived;
  final String source;

  factory AxoTask.fromJson(Map<String, dynamic> json) => AxoTask(
    recordId: json['id']?.toString() ?? '',
    taskId: json['taskId']?.toString() ?? '',
    title: json['title']?.toString() ?? '',
    points: _int(json['points']),
    icon: json['icon']?.toString() ?? 'star',
    optional: json['optional'] == true,
    todayOnly: json['todayOnly'] == true,
    weekdays: _intList(json['weekdays']),
    day: json['day']?.toString(),
    archived: json['archived'] == true,
    source: json['source']?.toString() ?? 'kid',
  );

  /// Whether this task belongs to [date].
  bool isDueOn(DateTime date) {
    if (todayOnly) return day != null && day == dayKey(date);
    return weekdays.isEmpty || weekdays.contains(date.weekday);
  }
}

/// The state of a task on one child day.
enum TaskStatus {
  pending('Pending'),
  submitted('Ready'),
  verified('Verified');

  const TaskStatus(this.label);

  final String label;

  static TaskStatus parse(String? raw) => switch (raw) {
    'submitted' => TaskStatus.submitted,
    'verified' => TaskStatus.verified,
    _ => TaskStatus.pending,
  };
}

/// One `task_statuses` row.
class TaskStatusRow {
  const TaskStatusRow({
    this.recordId,
    required this.taskId,
    required this.day,
    this.status = TaskStatus.pending,
    this.title = '',
    this.points = 0,
    this.icon = 'star',
    this.optional = false,
    this.updatedBy,
  });

  /// Null until the row exists on the server.
  final String? recordId;
  final String taskId;
  final String day;
  final TaskStatus status;
  final String title;
  final int points;
  final String icon;
  final bool optional;
  final String? updatedBy;

  bool get isRemote => recordId != null;

  factory TaskStatusRow.fromJson(Map<String, dynamic> json) => TaskStatusRow(
    recordId: json['id']?.toString(),
    taskId: json['taskId']?.toString() ?? '',
    day: json['day']?.toString() ?? '',
    status: TaskStatus.parse(json['status']?.toString()),
    title: json['title']?.toString() ?? '',
    points: _int(json['points']),
    icon: json['icon']?.toString() ?? 'star',
    optional: json['optional'] == true,
    updatedBy: json['updatedBy']?.toString(),
  );

  /// A pending row computed from a task the child has not uploaded yet.
  factory TaskStatusRow.expected(AxoTask task, String day) => TaskStatusRow(
    taskId: task.taskId,
    day: day,
    title: task.title,
    points: task.points,
    icon: task.icon,
    optional: task.optional,
  );

  TaskStatusRow withStatus(TaskStatus next) => TaskStatusRow(
    recordId: recordId,
    taskId: taskId,
    day: day,
    status: next,
    title: title,
    points: points,
    icon: icon,
    optional: optional,
    updatedBy: 'parent',
  );
}

/// A finished child day (`days` collection).
class DayRecord {
  const DayRecord({
    required this.day,
    this.completed = 0,
    this.total = 0,
    this.bonus = false,
    this.locked = false,
    this.highlight = '',
  });

  final String day;
  final int completed;
  final int total;
  final bool bonus;
  final bool locked;
  final String highlight;

  factory DayRecord.fromJson(Map<String, dynamic> json) => DayRecord(
    day: json['day']?.toString() ?? '',
    completed: _int(json['completed']),
    total: _int(json['total']),
    bonus: json['bonus'] == true,
    locked: json['locked'] == true,
    highlight: json['highlight']?.toString() ?? '',
  );

  DateTime? get date => parseDayKey(day);
}

/// One finished game round the child played (`game_plays`).
///
/// The kid app uploads these as they happen, so the parent can see today's
/// play without waiting for a day to close.
class GamePlay {
  const GamePlay({required this.gameId, this.at});

  /// The kid app's game id, e.g. `memory` or `times_tables`.
  final String gameId;

  /// When the round finished, in local time.
  final DateTime? at;

  factory GamePlay.fromJson(Map<String, dynamic> json) => GamePlay(
    gameId: json['gameId']?.toString() ?? '',
    at: parseServerDate(json['at']),
  );

  /// The local day this round belongs to, as `YYYY-MM-DD`.
  String? get day => at == null ? null : dayKey(at!);
}

/// One focus-timer session (`timer_sessions`).
///
/// The kid app upserts the same `sessionId`, so a running session becomes
/// completed once it ends.
class TimerSession {
  const TimerSession({
    required this.sessionId,
    this.reason = '',
    this.targetMillis = 0,
    this.elapsedMillis = 0,
    this.startedAt,
    this.endedAt,
    this.runningSince,
    this.status = 'completed',
  });

  final String sessionId;

  /// What the child set the timer for, typed by them.
  final String reason;
  final int targetMillis;
  final int elapsedMillis;
  final DateTime? startedAt;
  final DateTime? endedAt;

  /// Set only while the session is paused/running; when it last resumed.
  final DateTime? runningSince;

  /// `running`, `paused`, `completed` or `abandoned`.
  final String status;

  factory TimerSession.fromJson(Map<String, dynamic> json) => TimerSession(
    sessionId: json['sessionId']?.toString() ?? '',
    reason: json['reason']?.toString() ?? '',
    targetMillis: _int(json['targetMillis']),
    elapsedMillis: _int(json['elapsedMillis']),
    startedAt: parseServerDate(json['startedAt']),
    endedAt: parseServerDate(json['endedAt']),
    runningSince: parseServerDate(json['runningSince']),
    status: json['status']?.toString() ?? 'completed',
  );

  bool get isRunning => status == 'running';

  /// The moment the session counts towards: its end, or its start while open.
  DateTime? get anchor => endedAt ?? startedAt;

  /// The local day of [anchor], as `YYYY-MM-DD`.
  String? get day => anchor == null ? null : dayKey(anchor!);

  /// Focused time, including the part of a session still running.
  int get focusedMillis {
    final since = runningSince;
    if (!isRunning || since == null) return elapsedMillis;
    final live = DateTime.now().difference(since).inMilliseconds;
    return elapsedMillis + (live > 0 ? live : 0);
  }

  /// Whole focused minutes, rounded down.
  int get focusedMinutes => focusedMillis ~/ 60000;
}

/// One `link_codes` row.
class LinkCode {
  const LinkCode({
    required this.id,
    required this.code,
    required this.url,
    this.expiresAt,
    this.status = 'pending',
    this.deviceId,
  });

  final String id;
  final String code;
  final String url;
  final DateTime? expiresAt;
  final String status;
  final String? deviceId;

  bool get isPending => status == 'pending';
  bool get isClaimed => status == 'claimed';
  bool get isExpired =>
      status == 'expired' ||
      (expiresAt != null && expiresAt!.isBefore(DateTime.now()));

  LinkCode copyWith({String? status, String? deviceId}) => LinkCode(
    id: id,
    code: code,
    url: url,
    expiresAt: expiresAt,
    status: status ?? this.status,
    deviceId: deviceId ?? this.deviceId,
  );
}

/// The values the parent can edit on a task.
class TaskDraft {
  const TaskDraft({
    required this.title,
    required this.points,
    this.icon = 'star',
    this.optional = false,
    this.weekdays = const [],
    this.todayOnly = false,
    this.day,
  });

  final String title;
  final int points;
  final String icon;
  final bool optional;
  final List<int> weekdays;
  final bool todayOnly;
  final String? day;

  Map<String, dynamic> toJson() => {
    'title': title,
    'points': points,
    'icon': icon,
    'optional': optional,
    'todayOnly': todayOnly,
    'weekdays': weekdays,
    if (day != null && todayOnly) 'day': day,
  };
}

int _int(Object? raw) => switch (raw) {
  int value => value,
  num value => value.round(),
  String value => int.tryParse(value) ?? 0,
  _ => 0,
};

/// A `YYYY-MM-DD` day field, or null when empty.
String? _day(Object? raw) {
  final text = raw?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}

int? _nullableInt(Object? raw) {
  if (raw == null) return null;
  if (raw is num) return raw.round();
  if (raw is String) return int.tryParse(raw);
  return null;
}

List<int> _intList(Object? raw) {
  if (raw is! List) return const [];
  return [
    for (final item in raw)
      if (_nullableInt(item) != null) _nullableInt(item)!,
  ];
}
