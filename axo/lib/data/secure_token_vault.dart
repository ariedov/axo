import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'axo_sync_repository.dart';

/// Device token in the platform keystore (Android Keystore, iOS Keychain,
/// libsecret on Linux) instead of plain preferences.
class SecureTokenVault implements TokenVault {
  SecureTokenVault({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const key = 'axo_device_token';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() async {
    try {
      final value = await _storage.read(key: key);
      return value == null || value.isEmpty ? null : value;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String token) => _storage.write(key: key, value: token);

  @override
  Future<void> clear() async {
    try {
      await _storage.delete(key: key);
    } catch (_) {
      // Nothing to delete on a device without secure storage.
    }
  }
}
