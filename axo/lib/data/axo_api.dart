import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'parent_event.dart';

/// Why a call to the parent's Axo backend failed. The UI turns these into
/// localized copy, so no user-facing text lives here.
enum AxoApiError { network, unauthorized, notFound, server, badResponse }

class AxoApiException implements Exception {
  const AxoApiException(this.error, {this.statusCode, this.message});

  final AxoApiError error;
  final int? statusCode;

  /// Message from the server, when it sent one. Not shown to a child as is.
  final String? message;

  bool get isUnauthorized => error == AxoApiError.unauthorized;

  @override
  String toString() => 'AxoApiException($error, $statusCode, $message)';
}

/// What the backend returns once a link code is claimed. [token] is shown only
/// once and is the device's proof of identity on every later call.
class AxoLinkedDevice {
  const AxoLinkedDevice({
    required this.deviceId,
    required this.deviceName,
    required this.token,
    this.server,
  });

  final String deviceId;
  final String deviceName;
  final String token;
  final Uri? server;

  factory AxoLinkedDevice.fromJson(Map<String, dynamic> json) {
    final server = json['server'];
    return AxoLinkedDevice(
      deviceId: json['deviceId'] as String,
      deviceName: json['deviceName'] as String? ?? '',
      token: json['token'] as String,
      server: server is String && server.isNotEmpty
          ? Uri.tryParse(server)
          : null,
    );
  }
}

/// A task row as the backend stores it. The parent app may have created it, so
/// the kid app has to merge it into its own task list.
class AxoRemoteTask {
  const AxoRemoteTask({
    required this.taskId,
    required this.title,
    required this.points,
    required this.icon,
    required this.optional,
    required this.todayOnly,
    required this.weekdays,
    required this.archived,
  });

  final String taskId;
  final String title;
  final int points;
  final String icon;
  final bool optional;
  final bool todayOnly;
  final List<int> weekdays;
  final bool archived;

  factory AxoRemoteTask.fromJson(Map<String, dynamic> json) {
    final rawDays = json['weekdays'];
    return AxoRemoteTask(
      taskId: json['taskId'] as String,
      title: json['title'] as String? ?? '',
      points: (json['points'] as num?)?.toInt() ?? 0,
      icon: json['icon'] as String? ?? 'star',
      optional: json['optional'] == true,
      todayOnly: json['todayOnly'] == true,
      weekdays: [
        if (rawDays is List)
          for (final value in rawDays)
            if (value is num && value >= 1 && value <= 7) value.toInt(),
      ]..sort(),
      archived: json['archived'] == true,
    );
  }
}

/// A parent's decision about one task on one day.
class AxoRemoteStatus {
  const AxoRemoteStatus({
    required this.taskId,
    required this.day,
    required this.status,
    this.title,
    this.points,
    this.updatedBy,
  });

  final String taskId;
  final String day;

  /// `pending`, `submitted` or `verified`.
  final String status;
  final String? title;
  final int? points;

  /// `kid` when the phone's own upload wrote the row, `parent` when the parent
  /// app changed it. A kid row is an echo of local state, not a new decision.
  final String? updatedBy;

  factory AxoRemoteStatus.fromJson(Map<String, dynamic> json) {
    return AxoRemoteStatus(
      taskId: json['taskId'] as String,
      day: json['day'] as String? ?? '',
      status: json['status'] as String? ?? 'pending',
      title: json['title'] as String?,
      points: (json['points'] as num?)?.toInt(),
      updatedBy: json['updatedBy'] as String?,
    );
  }
}

/// A goal a parent created, edited, archived or marked redeemed in the parent
/// app.
class AxoRemoteGoal {
  const AxoRemoteGoal({
    required this.goalId,
    required this.title,
    required this.cost,
    required this.icon,
    required this.archived,
    this.completedOn,
  });

  final String goalId;
  final String title;
  final int cost;
  final String icon;
  final bool archived;

  /// `YYYY-MM-DD` when a parent marked the goal as redeemed.
  final String? completedOn;

  factory AxoRemoteGoal.fromJson(Map<String, dynamic> json) {
    return AxoRemoteGoal(
      goalId: json['goalId'] as String? ?? '',
      title: json['title'] as String? ?? '',
      cost: (json['cost'] as num?)?.toInt() ?? 0,
      icon: json['icon'] as String? ?? 'star',
      archived: json['archived'] == true,
      completedOn: goalDay(json['completedOn'] as String?),
    );
  }
}

/// A point change a parent queued for the child's phone, pending until this
/// device applies it through `adjustPoints` and acks it.
class AxoPointCommand {
  const AxoPointCommand({
    required this.id,
    required this.delta,
    this.title = '',
    this.by = '',
    this.goalId = '',
  });

  final String id;
  final int delta;
  final String title;
  final String by;

  /// Set when the command is the point cost of a parent-redeemed goal.
  final String goalId;

  bool get isAward => delta > 0;

  factory AxoPointCommand.fromJson(Map<String, dynamic> json) {
    return AxoPointCommand(
      id: json['id'] as String? ?? '',
      delta: (json['delta'] as num?)?.toInt() ?? 0,
      title: json['title'] as String? ?? '',
      by: json['by'] as String? ?? '',
      goalId: json['goalId'] as String? ?? '',
    );
  }
}

/// A strike a parent gave (or forgave) in the parent app, waiting to be
/// applied here. The phone applies it through its own strike code, so the
/// penalty and Axo's reaction stay the same as a strike given on the device.
class AxoStrikeCommand {
  const AxoStrikeCommand({
    required this.id,
    required this.action,
    this.by = '',
  });

  final String id;

  /// `add` gives a strike, `clear` forgives the current ones.
  final String action;
  final String by;

  bool get isAdd => action == 'add';
  bool get isClear => action == 'clear';

  factory AxoStrikeCommand.fromJson(Map<String, dynamic> json) {
    return AxoStrikeCommand(
      id: json['id'] as String? ?? '',
      action: json['action'] as String? ?? '',
      by: json['by'] as String? ?? '',
    );
  }
}

class AxoChanges {
  const AxoChanges({
    required this.serverTime,
    this.tasks = const [],
    this.statuses = const [],
    this.goals = const [],
    this.strikeCommands = const [],
    this.pointCommands = const [],
    this.events = const [],
  });

  final DateTime serverTime;
  final List<AxoRemoteTask> tasks;
  final List<AxoRemoteStatus> statuses;
  final List<AxoRemoteGoal> goals;
  final List<AxoStrikeCommand> strikeCommands;
  final List<AxoPointCommand> pointCommands;

  /// Parent actions (new task, verification, strike) still waiting to be
  /// acknowledged. Pushed alongside a message or only here — the phone shows
  /// each once and acks it either way.
  final List<ParentEvent> events;
}

class AxoUploadSummary {
  const AxoUploadSummary({
    this.days = 0,
    this.tasks = 0,
    this.statuses = 0,
    this.exportedAt,
    this.uploadId,
  });

  final int days;
  final int tasks;
  final int statuses;
  final DateTime? exportedAt;
  final String? uploadId;
}

/// Thin client for the kid-side endpoints of the parent backend
/// (`POST /api/axo/link/claim`, `/upload`, `GET /changes`).
class AxoApi {
  AxoApi({
    required this.server,
    http.Client? client,
    this.timeout = const Duration(seconds: 20),
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null;

  /// Backend base URL, e.g. `https://axo.example.com`.
  final Uri server;
  final Duration timeout;
  final http.Client _client;
  final bool _ownsClient;

  /// Claims [code]. [deviceId] is this phone's record from before a parent
  /// unlinked it: the server then reuses that record instead of starting a
  /// second, empty child. A device that is still linked is never reused, so
  /// sending the stored id unconditionally is safe.
  Future<AxoLinkedDevice> claim({
    required String code,
    String? name,
    String? platform,
    String? appVersion,
    String? deviceId,
  }) async {
    final json = await _post('/api/axo/link/claim', {
      'code': code,
      if (name != null && name.isNotEmpty) 'name': name,
      if (platform != null && platform.isNotEmpty) 'platform': platform,
      if (appVersion != null && appVersion.isNotEmpty) 'appVersion': appVersion,
      if (deviceId != null && deviceId.isNotEmpty) 'device': deviceId,
    });
    try {
      return AxoLinkedDevice.fromJson(json);
    } catch (_) {
      throw const AxoApiException(AxoApiError.badResponse);
    }
  }

  Future<AxoUploadSummary> upload({
    required String token,
    required String body,
    String? appVersion,
  }) async {
    final json = await _post(
      '/api/axo/upload',
      null,
      token: token,
      body: body,
      headers: {
        'Content-Type': 'application/json',
        if (appVersion != null && appVersion.isNotEmpty)
          'X-Axo-App-Version': appVersion,
      },
    );
    return AxoUploadSummary(
      days: (json['days'] as num?)?.toInt() ?? 0,
      tasks: (json['tasks'] as num?)?.toInt() ?? 0,
      statuses: (json['statuses'] as num?)?.toInt() ?? 0,
      exportedAt: _tryDate(json['exportedAt']),
      uploadId: json['uploadId'] as String?,
    );
  }

  Future<AxoChanges> changes({required String token, DateTime? since}) async {
    final query = since == null
        ? ''
        : '?since=${Uri.encodeQueryComponent(since.toUtc().toIso8601String())}';
    final json = await _get('/api/axo/changes$query', token: token);
    final tasks = json['tasks'];
    final statuses = json['taskStatuses'];
    final goals = json['goals'];
    final strikes = json['strikes'];
    final pointCommands = json['pointCommands'];
    final events = json['events'];
    return AxoChanges(
      serverTime: _tryDate(json['serverTime']) ?? DateTime.now().toUtc(),
      tasks: [
        if (tasks is List)
          for (final row in tasks)
            if (row is Map<String, dynamic>) AxoRemoteTask.fromJson(row),
      ],
      statuses: [
        if (statuses is List)
          for (final row in statuses)
            if (row is Map<String, dynamic>) AxoRemoteStatus.fromJson(row),
      ],
      goals: [
        if (goals is List)
          for (final row in goals)
            if (row is Map<String, dynamic>) AxoRemoteGoal.fromJson(row),
      ],
      strikeCommands: [
        if (strikes is List)
          for (final row in strikes)
            if (row is Map<String, dynamic>) AxoStrikeCommand.fromJson(row),
      ],
      pointCommands: [
        if (pointCommands is List)
          for (final row in pointCommands)
            if (row is Map<String, dynamic>) AxoPointCommand.fromJson(row),
      ],
      events: [
        if (events is List)
          for (final row in events)
            if (row is Map<String, dynamic>) ParentEvent.fromJson(row),
      ],
    );
  }

  /// Tells the server the given strike commands are applied, so they are not
  /// handed out again. Returns how many it marked.
  Future<int> ackStrikes({
    required String token,
    required List<String> ids,
  }) async {
    if (ids.isEmpty) return 0;
    final json = await _post('/api/axo/strikes/applied', {
      'ids': ids,
    }, token: token);
    return (json['applied'] as num?)?.toInt() ?? 0;
  }

  /// Tells the server the given point commands are applied, so they are not
  /// handed out again. Returns how many it marked.
  Future<int> ackPoints({
    required String token,
    required List<String> ids,
  }) async {
    if (ids.isEmpty) return 0;
    final json = await _post('/api/axo/points/applied', {
      'ids': ids,
    }, token: token);
    return (json['applied'] as num?)?.toInt() ?? 0;
  }

  /// Registers this phone's FCM token for push notifications from the parent.
  /// Replacing a token is fine; the server keeps one subscription per device.
  /// [token] is the device token that authorizes the call; [pushToken] is the
  /// FCM registration token being stored.
  Future<void> registerPush({
    required String token,
    required String pushToken,
    String? platform,
  }) async {
    await _post('/api/axo/push/register', {
      'token': pushToken,
      if (platform != null && platform.isNotEmpty) 'platform': platform,
    }, token: token);
  }

  /// Tells the server the given parent events were shown, so they are not
  /// handed out again. Returns how many it marked.
  Future<int> ackEvents({
    required String token,
    required List<String> ids,
  }) async {
    if (ids.isEmpty) return 0;
    final json = await _post('/api/axo/events/applied', {
      'ids': ids,
    }, token: token);
    return (json['applied'] as num?)?.toInt() ?? 0;
  }

  void close() {
    if (_ownsClient) _client.close();
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic>? payload, {
    String? token,
    String? body,
    Map<String, String>? headers,
  }) {
    return _send(
      () => _client.post(
        server.resolve(path),
        headers: {
          'Accept': 'application/json',
          ...?headers,
          if (payload != null) 'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
        body: body ?? (payload == null ? null : jsonEncode(payload)),
      ),
    );
  }

  Future<Map<String, dynamic>> _get(String path, {String? token}) {
    return _send(
      () => _client.get(
        server.resolve(path),
        headers: {
          'Accept': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
      ),
    );
  }

  Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() request,
  ) async {
    final http.Response response;
    try {
      response = await request().timeout(timeout);
    } on TimeoutException {
      throw const AxoApiException(AxoApiError.network);
    } on http.ClientException {
      throw const AxoApiException(AxoApiError.network);
    } catch (_) {
      throw const AxoApiException(AxoApiError.network);
    }

    final status = response.statusCode;
    if (status >= 200 && status < 300) {
      if (response.body.isEmpty) return const {};
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) return decoded;
      } catch (_) {}
      throw const AxoApiException(AxoApiError.badResponse);
    }

    String? message;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final value = decoded['message'] ?? decoded['error'];
        if (value is String && value.isNotEmpty) message = value;
      }
    } catch (_) {}

    throw AxoApiException(
      switch (status) {
        401 || 403 => AxoApiError.unauthorized,
        404 => AxoApiError.notFound,
        _ => AxoApiError.server,
      },
      statusCode: status,
      message: message,
    );
  }

  static DateTime? _tryDate(dynamic raw) {
    if (raw is! String || raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toUtc();
  }
}
