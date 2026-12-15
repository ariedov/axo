import 'dart:convert';

/// Parent point commands already applied on this phone. A lost ack makes the
/// server offer the same command again; this ledger stops the delta from
/// landing twice, exactly like the strike ledger.
class PointCommandsSnapshot {
  const PointCommandsSnapshot({this.appliedCommands = const []});

  /// Oldest first.
  final List<String> appliedCommands;

  Map<String, dynamic> toJson() => {'appliedCommands': appliedCommands};

  factory PointCommandsSnapshot.fromJson(Map<String, dynamic> json) {
    final applied = json['appliedCommands'];
    return PointCommandsSnapshot(
      appliedCommands: [
        if (applied is List)
          for (final value in applied)
            if (value is String && value.isNotEmpty) value,
      ],
    );
  }
}

abstract class PointCommandsRepository {
  Future<PointCommandsSnapshot> load();
  Future<void> save(PointCommandsSnapshot snapshot);
}

class LocalPointCommandsRepository implements PointCommandsRepository {
  LocalPointCommandsRepository(this._read, this._write);

  static const _key = 'point_commands_state';

  final Future<String?> Function(String key) _read;
  final Future<void> Function(String key, String value) _write;

  @override
  Future<PointCommandsSnapshot> load() async {
    final raw = await _read(_key);
    if (raw == null) return const PointCommandsSnapshot();
    return PointCommandsSnapshot.fromJson(
      jsonDecode(raw) as Map<String, dynamic>,
    );
  }

  @override
  Future<void> save(PointCommandsSnapshot snapshot) {
    return _write(_key, jsonEncode(snapshot.toJson()));
  }
}

class InMemoryPointCommandsRepository implements PointCommandsRepository {
  InMemoryPointCommandsRepository([
    this.snapshot = const PointCommandsSnapshot(),
  ]);

  PointCommandsSnapshot snapshot;

  @override
  Future<PointCommandsSnapshot> load() async => snapshot;

  @override
  Future<void> save(PointCommandsSnapshot snapshot) async {
    this.snapshot = snapshot;
  }
}
