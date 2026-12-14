import 'dart:convert';

/// Parent events this phone has already shown. An event id lands here from
/// either the FCM message handler or the sync pull; whichever path is first
/// shows the event, and the ledger stops the other one from showing it again.
/// Mirrors `strikes_repository.dart`'s applied-command ledger so a lost ack
/// cannot re-show or re-ack a duplicate.
class ParentEventsState {
  const ParentEventsState({
    this.seenEventIds = const [],
    this.pendingResumeSync = false,
  });

  /// Already-shown event ids, oldest first.
  final List<String> seenEventIds;

  /// Set by the FCM background handler (or a pull in the background) when a
  /// parent event arrived while the app was closed. The app forces a pull on
  /// the next resume so the task list reflects the notification the child just
  /// saw, and clears it after that sync succeeds.
  final bool pendingResumeSync;

  Map<String, dynamic> toJson() => {
    'seen': seenEventIds,
    'pendingResumeSync': pendingResumeSync,
  };

  factory ParentEventsState.fromJson(Map<String, dynamic> json) {
    final raw = json['seen'];
    return ParentEventsState(
      seenEventIds: [
        if (raw is List)
          for (final value in raw)
            if (value is String && value.isNotEmpty) value,
      ],
      pendingResumeSync: json['pendingResumeSync'] == true,
    );
  }
}

abstract class ParentEventsRepository {
  Future<ParentEventsState> load();
  Future<void> save(ParentEventsState state);
}

class LocalParentEventsRepository implements ParentEventsRepository {
  LocalParentEventsRepository(this._read, this._write);

  /// Shared with the FCM background handler, which may run in a separate
  /// isolate before the main app has loaded.
  static const key = 'parent_events';

  final Future<String?> Function(String key) _read;
  final Future<void> Function(String key, String value) _write;

  @override
  Future<ParentEventsState> load() async {
    final raw = await _read(key);
    if (raw == null) return const ParentEventsState();
    try {
      return ParentEventsState.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return const ParentEventsState();
    }
  }

  @override
  Future<void> save(ParentEventsState state) {
    return _write(key, jsonEncode(state.toJson()));
  }
}

class InMemoryParentEventsRepository implements ParentEventsRepository {
  InMemoryParentEventsRepository([this.state = const ParentEventsState()]);

  ParentEventsState state;

  @override
  Future<ParentEventsState> load() async => state;

  @override
  Future<void> save(ParentEventsState value) async {
    state = value;
  }
}
