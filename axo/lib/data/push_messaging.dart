import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_language.dart';
import 'axo_sync_repository.dart';
import 'language_repository.dart';
import 'local_reminders.dart';
import 'parent_event.dart';
import 'parent_events_repository.dart';
import 'parent_notifications.dart';
import '../strings.dart';

/// How the phone receives a parent's push. Kept behind an interface so tests
/// inject [FakePushMessaging] and never touch Firebase. Messages are data-only:
/// the app, not the push provider, decides what the child sees.
abstract class PushMessaging {
  /// The FCM registration token for this install, or null when Firebase is not
  /// configured on this platform or the token cannot be obtained.
  Future<String?> getToken();

  /// Data-only parent events received while the app is in the foreground.
  Stream<Map<String, dynamic>> get messages;

  /// Fires when the platform rotates this install's FCM token.
  Stream<String> get tokenRefresh;
}

/// Entry point for data-only push while the app is in the background or
/// terminated. It must be a top-level function: Firebase runs it in a separate
/// isolate with no UI. The event id goes straight into the persisted ledger
/// (so the sync pull does not show the same event twice) and the OS
/// notification is shown here.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (message.data['app'] != 'axo') return;
  final event = ParentEvent.fromPushData(message.data);
  if (event.id.isEmpty) return;

  final prefs = await SharedPreferences.getInstance();

  // A phone that is no longer linked must not surface parent actions: the
  // server stops pushing when a parent unlinks, and this re-checks the link
  // for anything already in flight when it arrives.
  final syncSnapshot = _restoreSyncSnapshot(prefs);
  if (!syncSnapshot.isLinked) return;

  S.language =
      AppLanguage.tryParse(prefs.getString(LocalLanguageRepository.key)) ??
      AppLanguage.uk;

  final ledger = LocalParentEventsRepository(
    (key) async => prefs.getString(key),
    (key, value) async {
      await prefs.setString(key, value);
    },
  );
  final seen = [...(await ledger.load()).seenEventIds];
  if (!seen.contains(event.id)) {
    seen.add(event.id);
    if (seen.length > 200) seen.removeAt(0);
    // The notification tells the child a parent action landed, so the next
    // resume should pull changes right away instead of waiting for the
    // freshness gate; the store clears this once the sync succeeds.
    await ledger.save(
      ParentEventsState(seenEventIds: seen, pendingResumeSync: true),
    );
  }

  await LocalReminderScheduler().showNow(parentEventReminder(event));
}

/// Real Firebase Cloud Messaging. Requires the platform Firebase config
/// (`google-services.json` on Android); without it every call fails quietly and
/// the app simply never registers, leaving the sync-pulled in-app path in
/// place.
class FirebasePushMessaging implements PushMessaging {
  FirebasePushMessaging() {
    if (_backgroundHandlerRegistered) return;
    _backgroundHandlerRegistered = true;
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  }

  static bool _backgroundHandlerRegistered = false;

  /// Firebase is initialized once per process; a registration retry calls
  /// [getToken] again, and re-initializing every time would only repeat work.
  static Future<bool> _initialized = _init();

  static Future<bool> _init() async {
    try {
      await Firebase.initializeApp();
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> getToken() async {
    if (!await _initialized) return null;
    try {
      await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      return await FirebaseMessaging.instance.getToken();
    } catch (_) {
      return null;
    }
  }

  @override
  Stream<Map<String, dynamic>> get messages => FirebaseMessaging.onMessage
      .where((message) => message.data['app'] == 'axo')
      .map((message) => message.data);

  @override
  Stream<String> get tokenRefresh => FirebaseMessaging.instance.onTokenRefresh;
}

/// The stored link snapshot for the background handler, or an unlinked one when
/// nothing is stored. Lets the background isolate re-check that the phone is
/// still linked before showing a parent action.
AxoSyncSnapshot _restoreSyncSnapshot(SharedPreferences prefs) {
  final raw = prefs.getString(LocalAxoSyncRepository.key);
  if (raw == null || raw.isEmpty) return const AxoSyncSnapshot();
  try {
    return AxoSyncSnapshot.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  } catch (_) {
    return const AxoSyncSnapshot();
  }
}

/// Test double: never touches the platform, but can be told to emit a token or
/// a message exactly like Firebase would.
class FakePushMessaging implements PushMessaging {
  FakePushMessaging({this.token});

  String? token;
  bool permissionRequested = false;

  final _messages = StreamController<Map<String, dynamic>>.broadcast();
  final _tokens = StreamController<String>.broadcast();

  @override
  Future<String?> getToken() async {
    permissionRequested = true;
    return token;
  }

  @override
  Stream<Map<String, dynamic>> get messages => _messages.stream;

  @override
  Stream<String> get tokenRefresh => _tokens.stream;

  /// Simulates a foreground data message from the parent.
  void receive(Map<String, dynamic> data) => _messages.add(data);

  /// Simulates the platform rotating the token.
  void rotateToken(String value) => _tokens.add(value);

  void dispose() {
    unawaited(_messages.close());
    unawaited(_tokens.close());
  }
}
