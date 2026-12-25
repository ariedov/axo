import 'dart:convert';

import '../config.dart';

class PreviousDayLockSettingsSnapshot {
  const PreviousDayLockSettingsSnapshot({
    this.enabled = AppConfig.defaultAutoLockPreviousDaysEnabled,
  });

  final bool enabled;

  Map<String, dynamic> toJson() => {'enabled': enabled};

  factory PreviousDayLockSettingsSnapshot.fromJson(Map<String, dynamic> json) {
    return PreviousDayLockSettingsSnapshot(
      enabled:
          json['enabled'] as bool? ??
          AppConfig.defaultAutoLockPreviousDaysEnabled,
    );
  }
}

abstract class PreviousDayLockSettingsRepository {
  Future<PreviousDayLockSettingsSnapshot> load();
  Future<void> save(PreviousDayLockSettingsSnapshot snapshot);
}

class LocalPreviousDayLockSettingsRepository
    implements PreviousDayLockSettingsRepository {
  LocalPreviousDayLockSettingsRepository(this._read, this._write);

  static const _key = 'previous_day_lock_settings';

  final Future<String?> Function(String key) _read;
  final Future<void> Function(String key, String value) _write;

  @override
  Future<PreviousDayLockSettingsSnapshot> load() async {
    final raw = await _read(_key);
    if (raw == null) return const PreviousDayLockSettingsSnapshot();
    return PreviousDayLockSettingsSnapshot.fromJson(
      jsonDecode(raw) as Map<String, dynamic>,
    );
  }

  @override
  Future<void> save(PreviousDayLockSettingsSnapshot snapshot) {
    return _write(_key, jsonEncode(snapshot.toJson()));
  }
}

class InMemoryPreviousDayLockSettingsRepository
    implements PreviousDayLockSettingsRepository {
  InMemoryPreviousDayLockSettingsRepository([
    this.snapshot = const PreviousDayLockSettingsSnapshot(),
  ]);

  PreviousDayLockSettingsSnapshot snapshot;

  @override
  Future<PreviousDayLockSettingsSnapshot> load() async => snapshot;

  @override
  Future<void> save(PreviousDayLockSettingsSnapshot snapshot) async {
    this.snapshot = snapshot;
  }
}
