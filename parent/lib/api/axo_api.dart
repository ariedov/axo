import '../models.dart';

/// A failure that should be shown to the parent as-is.
class AxoApiException implements Exception {
  const AxoApiException(this.message, {this.statusCode});

  final String message;

  /// The HTTP status the server answered with, when there was one.
  final int? statusCode;

  /// A collection the deployed backend does not have yet.
  bool get isMissing => statusCode == 404;

  @override
  String toString() => message;
}

/// Everything the parent app needs from the Axo backend.
///
/// [PocketBaseAxoApi] talks to the real server; tests use a fake.
abstract class AxoApi {
  /// Whether a stored parent session is available.
  bool get isSignedIn;

  Future<void> signIn({required String email, required String password});

  Future<void> signOut();

  /// The signed-in parent's family, or null when the account has none yet.
  Future<Family?> fetchFamily();

  /// Every child of the signed-in parent's family (never another family's).
  Future<List<ChildDevice>> fetchDevices();

  /// Renames one child of this parent's family.
  ///
  /// The name is what the parent app shows everywhere — the kid app's own
  /// report is usually just "Axo". Blank names are refused before the call.
  Future<ChildDevice> renameDevice({
    required String deviceId,
    required String name,
  });

  /// Unlinks a child: the phone's token stops working, so it cannot upload or
  /// pull any more, while every day it already sent stays in the family.
  ///
  /// The returned device carries `unlinkedAt`; unlinking twice is harmless.
  Future<ChildDevice> unlinkDevice(String deviceId);

  Future<DeviceState?> fetchDeviceState(String deviceId);

  Future<List<AxoTask>> fetchTasks(String deviceId);

  Future<List<TaskStatusRow>> fetchStatuses(String deviceId, String day);

  /// The `days` row for [day], if the child uploaded that day.
  Future<DayRecord?> fetchDay(String deviceId, String day);

  /// The newest [limit] `days` rows, newest first.
  /// Every day the server holds, newest first. [limit] is only for screens
  /// that want a fixed count; omitted means all of them, however far back.
  Future<List<DayRecord>> fetchDays(String deviceId, {int? limit});

  /// The newest games the child finished, newest first.
  ///
  /// Rounds are uploaded as they happen, so this includes today's.
  Future<List<GamePlay>> fetchGamePlays(String deviceId, {int limit = 100});

  /// The newest focus-timer sessions, newest first.
  Future<List<TimerSession>> fetchTimerSessions(
    String deviceId, {
    int limit = 50,
  });

  /// The newest strike commands for one child, newest first.
  ///
  /// [appliedAt] on a row is null until the child's phone has run it.
  Future<List<StrikeCommand>> fetchStrikeCommands(
    String deviceId, {
    int limit = 20,
  });

  /// Queues one strike for the child's phone to apply.
  Future<StrikeCommand> giveStrike(String deviceId);

  /// Queues clearing the child's strikes.
  Future<StrikeCommand> forgiveStrikes(String deviceId);

  /// The newest point awards/retractions for one child, newest first.
  ///
  /// [appliedAt] is null until the child's phone has applied the command.
  Future<List<PointCommand>> fetchPointCommands(
    String deviceId, {
    int limit = 20,
  });

  /// Queues a point change with a reason. Positive [delta] awards points,
  /// negative retracts them; zero and blank reasons are refused.
  Future<PointCommand> adjustPoints({
    required String deviceId,
    required int delta,
    required String title,
  });

  /// The child's active goals (archived ones are hidden).
  Future<List<AxoGoal>> fetchGoals(String deviceId);

  Future<AxoGoal> createGoal({
    required String deviceId,
    required String goalId,
    required GoalDraft draft,
  });

  Future<AxoGoal> updateGoal({
    required String recordId,
    required GoalDraft draft,
  });

  /// Archives a goal so it disappears from the child's list while staying in
  /// history.
  Future<void> archiveGoal(String recordId);

  /// Marks an active goal as redeemed today from the parent app. The server
  /// keeps the redemption date, and the kid app merges it on the next sync.
  /// Points are not changed here; use [adjustPoints] for that.
  Future<AxoGoal> markGoalRedeemed({required String recordId});

  Future<LinkCode> createLinkCode();

  /// The current state of a link code, or null when it was deleted.
  Future<LinkCode?> fetchLinkCode(String id);

  Future<void> deleteLinkCode(String id);

  Future<AxoTask> createTask({
    required String deviceId,
    required String taskId,
    required TaskDraft draft,
  });

  Future<AxoTask> updateTask({
    required String recordId,
    required String deviceId,
    required TaskDraft draft,
  });

  Future<void> archiveTask(String recordId);

  /// Creates a status row the child has not uploaded yet.
  Future<TaskStatusRow> createStatus({
    required String deviceId,
    required TaskStatusRow row,
    required TaskStatus status,
  });

  Future<TaskStatusRow> updateStatus({
    required String recordId,
    required TaskStatus status,
  });
}
