import '../strings.dart';

/// A parent's action on its way to this phone: a new task, a task edit, a
/// verification, or a strike. The backend records these as `push_events`
/// rows; this is the parsed form both the FCM message handler and the sync
/// pull build. Copy is not carried in the payload — it is composed here in the
/// child's own language via [S], so a Ukrainian child and an English child see
/// the same action in their own words.
class ParentEvent {
  const ParentEvent({
    required this.id,
    required this.kind,
    this.taskId,
    this.taskTitle,
    this.day,
    this.points,
    this.by,
    this.optional = false,
  });

  /// The event kinds the backend may send. Keep in sync with
  /// `backend/internal/server/push.go`.
  static const kindTaskAdded = 'task_added';
  static const kindTaskUpdated = 'task_updated';
  static const kindTaskArchived = 'task_archived';
  static const kindTaskVerified = 'task_verified';
  static const kindTaskSubmitted = 'task_submitted';
  static const kindStrikeAdded = 'strike_added';
  static const kindStrikeCleared = 'strike_cleared';

  final String id;
  final String kind;
  final String? taskId;
  final String? taskTitle;
  final String? day;
  final int? points;

  /// Who did it, filled for strikes.
  final String? by;
  final bool optional;

  /// Parses a `push_events` row as returned by `/api/axo/changes`.
  factory ParentEvent.fromJson(Map<String, dynamic> json) {
    final raw = json['data'];
    final fields = raw is Map<String, dynamic>
        ? raw
        : const <String, dynamic>{};
    return ParentEvent(
      id: json['id'] as String? ?? '',
      kind: json['kind'] as String? ?? '',
      taskId: (fields['taskId'] as String?) ?? (json['taskId'] as String?),
      taskTitle: fields['taskTitle'] as String?,
      day: fields['day'] as String?,
      points: (fields['points'] as num?)?.toInt(),
      by: fields['by'] as String?,
      optional: fields['optional'] == true || json['optional'] == true,
    );
  }

  /// Parses the `data` map of an FCM message. Data-only push keeps the parent
  /// decision out of any notification payload: the app, not the push provider,
  /// renders [title] and [body]. FCM delivers every value as a string, so
  /// numeric fields are parsed rather than cast.
  factory ParentEvent.fromPushData(Map<String, dynamic> data) {
    return ParentEvent(
      id: data['event'] as String? ?? '',
      kind: data['kind'] as String? ?? '',
      taskId: data['taskId'] as String?,
      taskTitle: data['taskTitle'] as String?,
      day: data['day'] as String?,
      points:
          int.tryParse(data['points']?.toString() ?? '') ??
          (data['points'] as num?)?.toInt(),
      by: data['by'] as String?,
      optional: data['optional'] == true || data['optional'] == 'true',
    );
  }

  /// Notification / banner title, localized.
  String get title => switch (kind) {
    kindTaskAdded => S.parentTaskAddedTitle,
    kindTaskUpdated => S.parentTaskUpdatedTitle,
    kindTaskArchived => S.parentTaskArchivedTitle,
    kindTaskVerified => S.parentTaskVerifiedTitle,
    kindTaskSubmitted => S.parentTaskSubmittedTitle,
    kindStrikeAdded => S.parentStrikeAddedTitle,
    kindStrikeCleared => S.parentStrikeClearedTitle,
    _ => S.parentEventTitle,
  };

  /// Notification / banner body, localized.
  String get body {
    final name = taskTitle ?? '';
    return switch (kind) {
      kindTaskAdded => name.isEmpty ? S.parentTaskAddedBody : name,
      kindTaskUpdated => name.isEmpty ? S.parentTaskUpdatedBody : name,
      kindTaskArchived => name.isEmpty ? S.parentTaskArchivedBody : name,
      kindTaskVerified =>
        points != null && points! > 0
            ? S.parentTaskVerifiedBody(name, points!)
            : name,
      kindTaskSubmitted => name.isEmpty ? S.parentTaskSubmittedBody : name,
      kindStrikeAdded =>
        by != null && by!.isNotEmpty
            ? S.parentStrikeAddedBy(by!)
            : S.parentStrikeAddedBody,
      kindStrikeCleared =>
        by != null && by!.isNotEmpty
            ? S.parentStrikeClearedBy(by!)
            : S.parentStrikeClearedBody,
      _ => name,
    };
  }
}
