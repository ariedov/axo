import 'dart:convert';

import 'axo_api.dart';

/// Where this phone stands with the parent backend: which server, which device
/// record, and when it last talked to it. The device token is not here; it
/// lives in [TokenVault] (the platform keystore).
class AxoSyncSnapshot {
  const AxoSyncSnapshot({
    this.server,
    this.deviceId,
    this.deviceName,
    this.lastSyncedAt,
    this.lastUploadedAt,
    this.lastUploadHash,
  });

  /// Backend base URL without a trailing slash, e.g. `https://axo.example.com`.
  final String? server;
  final String? deviceId;
  final String? deviceName;

  /// Server clock of the newest change this phone has already applied.
  final DateTime? lastSyncedAt;

  /// Local time of the newest export this phone sent.
  final DateTime? lastUploadedAt;

  /// Fingerprint of the payload last sent, so an unchanged export is not
  /// uploaded again.
  final String? lastUploadHash;

  bool get isLinked => server != null && server!.isNotEmpty && deviceId != null;

  Uri? get serverUri {
    final value = server;
    if (value == null || value.isEmpty) return null;
    return Uri.tryParse(value);
  }

  AxoSyncSnapshot copyWith({
    String? server,
    String? deviceId,
    String? deviceName,
    DateTime? lastSyncedAt,
    DateTime? lastUploadedAt,
    String? lastUploadHash,
    bool clearLink = false,
  }) {
    if (clearLink) {
      return AxoSyncSnapshot(lastSyncedAt: lastSyncedAt);
    }
    return AxoSyncSnapshot(
      server: server ?? this.server,
      deviceId: deviceId ?? this.deviceId,
      deviceName: deviceName ?? this.deviceName,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastUploadedAt: lastUploadedAt ?? this.lastUploadedAt,
      lastUploadHash: lastUploadHash ?? this.lastUploadHash,
    );
  }

  Map<String, dynamic> toJson() => {
    if (server != null) 'server': server,
    if (deviceId != null) 'deviceId': deviceId,
    if (deviceName != null) 'deviceName': deviceName,
    if (lastSyncedAt != null)
      'lastSyncedAt': lastSyncedAt!.toUtc().toIso8601String(),
    if (lastUploadedAt != null)
      'lastUploadedAt': lastUploadedAt!.toUtc().toIso8601String(),
    if (lastUploadHash != null) 'lastUploadHash': lastUploadHash,
  };

  factory AxoSyncSnapshot.fromJson(Map<String, dynamic> json) {
    DateTime? date(dynamic raw) =>
        raw is String ? DateTime.tryParse(raw)?.toLocal() : null;
    return AxoSyncSnapshot(
      server: json['server'] as String?,
      deviceId: json['deviceId'] as String?,
      deviceName: json['deviceName'] as String?,
      lastSyncedAt: date(json['lastSyncedAt']),
      lastUploadedAt: date(json['lastUploadedAt']),
      lastUploadHash: json['lastUploadHash'] as String?,
    );
  }
}

/// Keeps the device token out of plain preferences.
abstract class TokenVault {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> clear();
}

class InMemoryTokenVault implements TokenVault {
  InMemoryTokenVault([this.token]);

  String? token;

  @override
  Future<String?> read() async => token;

  @override
  Future<void> write(String value) async {
    token = value;
  }

  @override
  Future<void> clear() async {
    token = null;
  }
}

abstract class AxoSyncRepository {
  Future<AxoSyncSnapshot> load();
  Future<void> save(AxoSyncSnapshot snapshot);
  Future<String?> readToken();
  Future<void> writeToken(String? token);
}

class LocalAxoSyncRepository implements AxoSyncRepository {
  LocalAxoSyncRepository(this._read, this._write, {required this.tokenVault});

  static const key = 'axo_sync';

  final Future<String?> Function(String key) _read;
  final Future<void> Function(String key, String value) _write;
  final TokenVault tokenVault;

  @override
  Future<AxoSyncSnapshot> load() async {
    final raw = await _read(key);
    if (raw == null || raw.isEmpty) return const AxoSyncSnapshot();
    try {
      return AxoSyncSnapshot.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const AxoSyncSnapshot();
    }
  }

  @override
  Future<void> save(AxoSyncSnapshot snapshot) {
    return _write(key, jsonEncode(snapshot.toJson()));
  }

  @override
  Future<String?> readToken() => tokenVault.read();

  @override
  Future<void> writeToken(String? token) async {
    if (token == null || token.isEmpty) {
      await tokenVault.clear();
      return;
    }
    await tokenVault.write(token);
  }
}

class InMemoryAxoSyncRepository implements AxoSyncRepository {
  InMemoryAxoSyncRepository([AxoSyncSnapshot? snapshot, this.token])
    : snapshot = snapshot ?? const AxoSyncSnapshot();

  AxoSyncSnapshot snapshot;
  String? token;

  @override
  Future<AxoSyncSnapshot> load() async => snapshot;

  @override
  Future<void> save(AxoSyncSnapshot value) async {
    snapshot = value;
  }

  @override
  Future<String?> readToken() async => token;

  @override
  Future<void> writeToken(String? value) async {
    token = value;
  }
}

/// Failure of a link or sync attempt, mapped from the client's error so the UI
/// can pick the localized sentence.
enum AxoSyncFailure {
  notLinked,
  network,
  unauthorized,
  codeNotFound,
  server,
  badResponse,
  storage;

  static AxoSyncFailure from(AxoApiException error) {
    return switch (error.error) {
      AxoApiError.network => AxoSyncFailure.network,
      AxoApiError.unauthorized => AxoSyncFailure.unauthorized,
      AxoApiError.notFound => AxoSyncFailure.codeNotFound,
      AxoApiError.badResponse => AxoSyncFailure.badResponse,
      AxoApiError.server => AxoSyncFailure.server,
    };
  }
}
