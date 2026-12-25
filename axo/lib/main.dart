import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:shared_preferences/shared_preferences.dart';

import 'data/audio_service.dart';
import 'data/achievements.dart';
import 'data/axo_link_request.dart';
import 'data/axo_state.dart';
import 'data/axo_sync_repository.dart';
import 'data/secure_token_vault.dart';
import 'data/completion_bonus.dart';
import 'data/day_highlight_settings.dart';
import 'data/day_history_repository.dart';
import 'data/game_limit.dart';
import 'data/goal_repository.dart';
import 'data/language_repository.dart';
import 'data/local_reminders.dart';
import 'data/onboarding_flags.dart';
import 'data/parent_auth.dart';
import 'data/parent_event.dart';
import 'data/parent_events_repository.dart';
import 'data/point_commands_repository.dart';
import 'data/points_repository.dart';
import 'data/previous_day_lock_settings.dart';
import 'data/game_plays.dart';
import 'data/game_recents.dart';
import 'data/push_messaging.dart';
import 'data/reminder_settings.dart';
import 'data/strikes_repository.dart';
import 'data/task_repository.dart';
import 'data/timer_repository.dart';
import 'screens/home_screen.dart';
import 'widgets/completion_bonus_dialog.dart';
import 'strings.dart';
import 'screens/onboarding_screen.dart';
import 'state/habit_scope.dart';
import 'state/habit_store.dart';
import 'theme.dart';
import 'widgets/link_sync_text.dart';
import 'widgets/settings_sheet.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AudioService.instance.preload();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    ),
  );
  final prefs = await SharedPreferences.getInstance();
  final store = HabitStore(
    pointsRepo: LocalPointsRepository(
      (key, fallback) async => prefs.getInt(key) ?? fallback,
      (key, value) async {
        await prefs.setInt(key, value);
      },
    ),
    taskRepo: LocalTaskRepository((key) async => prefs.getString(key), (
      key,
      value,
    ) async {
      await prefs.setString(key, value);
    }),
    parentAuth: LocalParentAuth((key) async => prefs.getString(key), (
      key,
      value,
    ) async {
      await prefs.setString(key, value);
    }),
    gamePlays: LocalGamePlaysRepository((key) async => prefs.getString(key), (
      key,
      value,
    ) async {
      await prefs.setString(key, value);
    }),
    gameRecents: LocalGameRecentsRepository(
      (key) async => prefs.getString(key),
      (key, value) async {
        await prefs.setString(key, value);
      },
    ),
    achievementsRepo: LocalAchievementsRepository(
      (key) async => prefs.getString(key),
      (key, value) async {
        await prefs.setString(key, value);
      },
    ),
    goalRepo: LocalGoalRepository((key) async => prefs.getString(key), (
      key,
      value,
    ) async {
      await prefs.setString(key, value);
    }),
    historyRepo: LocalDayHistoryRepository(
      (key) async => prefs.getString(key),
      (key, value) async {
        await prefs.setString(key, value);
      },
    ),
    onboardingFlags: LocalOnboardingFlags((key) async => prefs.getBool(key), (
      key,
      value,
    ) async {
      await prefs.setBool(key, value);
    }),
    strikesRepo: LocalStrikesRepository((key) async => prefs.getString(key), (
      key,
      value,
    ) async {
      await prefs.setString(key, value);
    }),
    pointCommandsRepo: LocalPointCommandsRepository(
      (key) async => prefs.getString(key),
      (key, value) async {
        await prefs.setString(key, value);
      },
    ),
    axoRepo: LocalAxoRepository((key) async => prefs.getString(key), (
      key,
      value,
    ) async {
      await prefs.setString(key, value);
    }),
    gameLimitRepo: LocalGameLimitRepository(
      (key) async => prefs.getString(key),
      (key, value) async {
        await prefs.setString(key, value);
      },
    ),
    completionBonusRepo: LocalCompletionBonusRepository(
      (key) async => prefs.getString(key),
      (key, value) async {
        await prefs.setString(key, value);
      },
    ),
    dayHighlightSettingsRepo: LocalDayHighlightSettingsRepository(
      (key) async => prefs.getString(key),
      (key, value) async {
        await prefs.setString(key, value);
      },
    ),
    previousDayLockSettingsRepo: LocalPreviousDayLockSettingsRepository(
      (key) async => prefs.getString(key),
      (key, value) async {
        await prefs.setString(key, value);
      },
    ),
    timerRepo: LocalTimerRepository((key) async => prefs.getString(key), (
      key,
      value,
    ) async {
      await prefs.setString(key, value);
    }),
    reminderSettingsRepo: LocalReminderSettingsRepository(
      (key) async => prefs.getString(key),
      (key, value) async {
        await prefs.setString(key, value);
      },
    ),
    reminders: LocalReminderScheduler(),
    languageRepo: LocalLanguageRepository((key) async => prefs.getString(key), (
      key,
      value,
    ) async {
      await prefs.setString(key, value);
    }),
    syncRepo: LocalAxoSyncRepository((key) async => prefs.getString(key), (
      key,
      value,
    ) async {
      await prefs.setString(key, value);
    }, tokenVault: SecureTokenVault()),
    parentEventsRepo: LocalParentEventsRepository(
      (key) async => prefs.getString(key),
      (key, value) async {
        await prefs.setString(key, value);
      },
    ),
    // The FCM background handler writes the ledger from a separate isolate,
    // which has its own SharedPreferences cache; reload before re-reading it
    // on resume so a notification that landed while the app was closed forces
    // a pull.
    reloadStorage: () async {
      await prefs.reload();
    },
    deviceLocale: WidgetsBinding.instance.platformDispatcher.locale,
  );
  await store.load();
  runApp(AxolotlApp(store: store));
}

class AxolotlApp extends StatefulWidget {
  const AxolotlApp({super.key, required this.store, this.pushMessaging});

  final HabitStore store;

  /// FCM transport; a platform-less fake in tests, the real Firebase wiring on
  /// devices. Null means "not wired" and the app simply never registers.
  final PushMessaging? pushMessaging;

  @override
  State<AxolotlApp> createState() => _AxolotlAppState();
}

class _AxolotlAppState extends State<AxolotlApp> with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  StreamSubscription<Uri>? _linkSubscription;
  StreamSubscription<Map<String, dynamic>>? _pushSubscription;
  StreamSubscription<String>? _pushTokenSubscription;
  PushMessaging? _push;
  String? _registeredPushToken;
  Timer? _pushRetryTimer;
  var _pushRetryCount = 0;
  bool _pushAttempted = false;
  bool _linkDialogOpen = false;
  bool _dayBonusDialogOpen = false;
  bool _parentEventBannerOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.store.addListener(_offerPendingConnect);
    widget.store.addListener(_offerDayBonuses);
    widget.store.addListener(_offerParentEvents);
    // Every linking path (deep link, scanner, pairing sheet) ends in
    // connectDevice; registering the push token there covers them all.
    widget.store.onLinked = _registerPushToken;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(widget.store.syncReminders());
      unawaited(_listenForLinks());
      unawaited(_refreshThenSync());
      unawaited(_setupPush());
    });
  }

  @override
  void dispose() {
    widget.store.removeListener(_offerPendingConnect);
    widget.store.removeListener(_offerDayBonuses);
    widget.store.removeListener(_offerParentEvents);
    unawaited(_linkSubscription?.cancel());
    unawaited(_pushSubscription?.cancel());
    unawaited(_pushTokenSubscription?.cancel());
    _pushRetryTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Wires FCM: foreground messages surface as in-app banners, a rotated token
  /// re-registers, and the background handler (registered by the real widget)
  /// shows OS notifications while the app is not on screen. Platforms without
  /// Firebase (the web build) simply skip all of it.
  Future<void> _setupPush() async {
    if (_pushAttempted) return;
    _pushAttempted = true;
    try {
      _push = widget.pushMessaging ?? FirebasePushMessaging();
    } catch (_) {
      _push = null;
      return;
    }
    final push = _push;
    if (push == null) return;
    try {
      _pushSubscription = push.messages.listen((data) {
        final event = ParentEvent.fromPushData(data);
        if (event.id.isEmpty) return;
        widget.store.receiveParentEvent(event);
        // Show the snackbar now and pull the changes right after, so the list
        // matches what the child just saw instead of waiting for the poll.
        widget.store.pullAfterParentEvent();
      });
    } catch (_) {
      // No push on this platform; the sync pull still shows events in-app.
    }
    try {
      _pushTokenSubscription = push.tokenRefresh.listen((_) {
        _registeredPushToken = null;
        unawaited(_registerPushToken());
      });
    } catch (_) {}
    await _registerPushToken();
  }

  /// Fetches the FCM token and hands it to the store to register, once per
  /// token. Linking again or a rotation resets [_registeredPushToken]. A failed
  /// registration is retried a few times with a backoff, so a blip at link time
  /// is not silently left dead for the whole session.
  Future<void> _registerPushToken() async {
    final push = _push;
    if (push == null || !widget.store.isLinked || widget.store.syncRevoked) {
      return;
    }
    String? token;
    try {
      token = await push.getToken();
    } catch (_) {
      return;
    }
    if (token == null || token.isEmpty || token == _registeredPushToken) return;
    final ok = await widget.store.registerPushToken(token);
    if (!mounted) return;
    if (ok) {
      _registeredPushToken = token;
      _pushRetryCount = 0;
      return;
    }
    // Failed: remember nothing (so a rotation or link still re-registers) and
    // retry a handful of times, then leave it for the next link or token
    // refresh if the backend is still unreachable.
    if (_pushRetryCount < 5) {
      _pushRetryCount++;
      _pushRetryTimer?.cancel();
      _pushRetryTimer = Timer(
        Duration(seconds: 30 * _pushRetryCount),
        () => unawaited(_registerPushToken()),
      );
    }
  }

  /// Pairing starts in the parent app: its QR code opens `axo://connect`.
  Future<void> _listenForLinks() async {
    try {
      final links = AppLinks();
      final initial = await links.getInitialLink();
      if (initial != null) _acceptLink(initial);
      _linkSubscription = links.uriLinkStream.listen(_acceptLink);
    } catch (_) {
      // No deep-link support on this platform; the code can still be typed in
      // parent settings.
    }
  }

  void _acceptLink(Uri uri) {
    final request = AxoLinkRequest.tryParse(uri.toString());
    if (request == null) return;
    widget.store.offerConnect(request);
  }

  void _offerPendingConnect() {
    final request = widget.store.pendingConnect;
    if (request == null || _linkDialogOpen) return;
    _linkDialogOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        _linkDialogOpen = false;
        return;
      }
      unawaited(_confirmConnect(request));
    });
  }

  /// A refresh can finish days the parent verified in their app. Show the same
  /// completion dialog the live flow shows, once per day, oldest first.
  void _offerDayBonuses() {
    if (_dayBonusDialogOpen || widget.store.pendingDayBonuses.isEmpty) return;
    _dayBonusDialogOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        while (mounted && widget.store.pendingDayBonuses.isNotEmpty) {
          final bonus = widget.store.pendingDayBonuses.first;
          final context = _navigator.currentContext;
          if (context == null) break;
          await showCompletionBonusDialog(
            context,
            points: bonus.points,
            streakPoints: bonus.streakPoints,
            day: bonus.day,
          );
          widget.store.dismissDayBonus(bonus);
        }
      } finally {
        _dayBonusDialogOpen = false;
      }
    });
  }

  /// A parent action (new task, verification, strike) that arrived while the
  /// app was open surfaces as a snackbar, one at a time. The OS notification
  /// path covers the closed app; both dedupe on the event id ledger.
  void _offerParentEvents() {
    if (_parentEventBannerOpen || widget.store.pendingParentEvents.isEmpty) {
      return;
    }
    _parentEventBannerOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        while (mounted && widget.store.pendingParentEvents.isNotEmpty) {
          final event = widget.store.pendingParentEvents.first;
          final messenger = _messenger.currentState;
          if (messenger == null) break;
          showParentToast(messenger, '${event.title}\n${event.body}');
          widget.store.dismissParentEvent(event);
        }
      } finally {
        _parentEventBannerOpen = false;
      }
    });
  }

  Future<void> _confirmConnect(AxoLinkRequest request) async {
    final server = request.server ?? widget.store.sync.serverUri;
    final navigatorContext = _navigator.currentContext;
    if (navigatorContext == null) {
      _linkDialogOpen = false;
      return;
    }
    final confirmed = await showDialog<bool>(
      context: navigatorContext,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: Text(S.linkConnectTitle),
        content: Text(S.linkConnectBody(request.code, server?.authority ?? '')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(S.linkConnectLater),
          ),
          FilledButton(
            key: const Key('connect-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(S.linkConnectConfirm),
          ),
        ],
      ),
    );
    _linkDialogOpen = false;
    if (confirmed != true) {
      widget.store.dismissConnect();
      return;
    }
    final ok = await widget.store.connectDevice(request);
    _messenger.currentState?.hideCurrentSnackBar();
    _messenger.currentState?.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? S.linkConnected
              : '${S.linkFailed}: ${syncFailureText(widget.store.syncFailure)}',
        ),
      ),
    );
  }

  void _syncIfStale() {
    if (!widget.store.isLinked || !widget.store.shouldSyncOnResume) return;
    unawaited(widget.store.syncNow());
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    final locale = locales != null && locales.isNotEmpty
        ? locales.first
        : WidgetsBinding.instance.platformDispatcher.locale;
    widget.store.applyDeviceLocale(locale);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_onResumed());
    } else if (state == AppLifecycleState.paused) {
      unawaited(widget.store.setAppForeground(false));
    }
  }

  /// The FCM background handler may have written the ledger (and the
  /// resume-sync flag) from a separate isolate while the app was closed; reload
  /// storage and re-read it before the freshness gate decides whether to pull.
  /// Used on resume and once after the first frame, so both a warm resume and a
  /// cold start honor a notification that landed while the app was away.
  Future<void> _refreshThenSync() async {
    await widget.store.refreshParentEventsFromStorage();
    _syncIfStale();
  }

  Future<void> _onResumed() async {
    unawaited(widget.store.setAppForeground(true));
    await _refreshThenSync();
  }

  @override
  Widget build(BuildContext context) {
    return HabitScope(
      store: widget.store,
      child: AnimatedBuilder(
        animation: widget.store,
        builder: (context, _) {
          return MaterialApp(
            title: S.appName,
            navigatorKey: _navigator,
            scaffoldMessengerKey: _messenger,
            debugShowCheckedModeBanner: false,
            locale: widget.store.language.locale,
            supportedLocales: const [Locale('uk'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.cute,
            home: widget.store.needsOnboarding
                ? const OnboardingScreen()
                : const HomeScreen(),
          );
        },
      ),
    );
  }
}
