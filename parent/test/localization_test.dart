import 'package:axo_parent/data/app_language.dart';
import 'package:axo_parent/models.dart';
import 'package:axo_parent/screens/child_screen.dart';
import 'package:axo_parent/screens/login_screen.dart';
import 'package:axo_parent/state/language_controller.dart';
import 'package:axo_parent/strings.dart';
import 'package:axo_parent/theme.dart';
import 'package:axo_parent/util/dates.dart';
import 'package:axo_parent/widgets/activity_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_api.dart';

Widget _wrap(Widget child) => MaterialApp(theme: buildAxoTheme(), home: child);

void main() {
  setUp(() => S.language = AppLanguage.uk);
  tearDown(() => S.language = AppLanguage.en);

  testWidgets('the login screen speaks Ukrainian', (tester) async {
    await tester.pumpWidget(
      _wrap(LoginScreen(api: FakeAxoApi(), onSignedIn: () {})),
    );

    expect(find.text('Axo для батьків'), findsOneWidget);
    expect(
      find.text('Бачте день дитини й радійте разом із нею.'),
      findsOneWidget,
    );
    expect(find.text('Ел. пошта'), findsOneWidget);
    expect(find.text('Пароль'), findsOneWidget);
    expect(find.text('Увійти'), findsOneWidget);
    expect(find.text('Axo for parents'), findsNothing);
  });

  testWidgets('validation messages are Ukrainian', (tester) async {
    final api = FakeAxoApi();
    await tester.pumpWidget(_wrap(LoginScreen(api: api, onSignedIn: () {})));

    await tester.enterText(find.byKey(const Key('login-email')), 'dad');
    await tester.enterText(find.byKey(const Key('login-password')), 'secret1');
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pump();

    expect(find.text('Це не схоже на електронну пошту.'), findsOneWidget);
    expect(api.signedInEmails, isEmpty);
  });

  testWidgets('a sign-in failure keeps its meaning, not its English', (
    tester,
  ) async {
    final api = FakeAxoApi()..signInError = 'Wrong email or password.';
    await tester.pumpWidget(_wrap(LoginScreen(api: api, onSignedIn: () {})));

    await tester.enterText(
      find.byKey(const Key('login-email')),
      'dad@axo.local',
    );
    await tester.enterText(find.byKey(const Key('login-password')), 'nope');
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();

    expect(find.text('Невірна пошта або пароль.'), findsOneWidget);
  });

  testWidgets('the child screen speaks Ukrainian', (tester) async {
    const device = ChildDevice(id: 'dev1', name: 'Мія', platform: 'android');
    final api = FakeAxoApi(
      states: {'dev1': const DeviceState(points: 31, axoBond: 88)},
      tasks: {
        'dev1': [
          AxoTask(
            recordId: 'rec-a',
            taskId: 'a',
            title: 'Почистити зуби',
            points: 5,
            icon: 'teeth',
          ),
        ],
      },
      days: {
        'dev1': [
          DayRecord(
            day: dayKey(DateTime.now()),
            completed: 1,
            total: 3,
            bonus: true,
          ),
        ],
      },
    );

    await tester.pumpWidget(_wrap(ChildScreen(api: api, device: device)));
    await tester.pumpAndSettle();

    expect(find.text('Обов’язкові'), findsOneWidget);
    expect(find.text('Додаткові'), findsOneWidget);
    expect(find.text('Очікує'), findsOneWidget);
    expect(find.text('Сьогодні 1/3'), findsOneWidget);
    expect(find.text('Настрій Axo: радісний'), findsOneWidget);
    expect(find.text('Зв’язок 88%'), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const Key('pick-day')), 300);
    await tester.pumpAndSettle();
    expect(find.text('Історія'), findsOneWidget);
    expect(find.text('Сьогодні'), findsWidgets);
    expect(find.text('Mandatory'), findsNothing);
  });

  testWidgets('the language button flips Ukrainian and English', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final controller = LanguageController(prefs, initial: AppLanguage.uk);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      LanguageScope(
        controller: controller,
        child: AnimatedBuilder(
          animation: controller,
          builder: (context, _) =>
              _wrap(LoginScreen(api: FakeAxoApi(), onSignedIn: () {})),
        ),
      ),
    );
    expect(find.text('Увійти'), findsOneWidget);

    await tester.tap(find.byKey(const Key('language-toggle')));
    await tester.pumpAndSettle();

    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Увійти'), findsNothing);
    expect(prefs.getString('axo_parent_language'), 'en');
  });

  test('Ukrainian plurals and day labels', () {
    expect(S.pointsLong(1), '1 бал');
    expect(S.pointsLong(3), '3 бали');
    expect(S.pointsLong(5), '5 балів');
    expect(S.pointsLong(21), '21 бал');
    expect(S.pointsLong(112), '112 балів');
    expect(S.pointsShort(42), '42 б.');
    expect(S.statusLabel(TaskStatus.verified), 'Перевірено');
    expect(S.weekdayShort(1), 'Пн');
    expect(S.weekdayShort(7), 'Нд');
    expect(S.shortDayLabel(DateTime(2026, 12, 8)), 'Вт 8');
    expect(S.uploadLabel(DateTime(2026, 12, 12, 8, 5)), '12 грудня, 08:05');
    expect(S.uploadLabel(null), 'Ще не було завантажень');
    expect(S.apiError('Axo server error (500).'), 'Помилка сервера Axo (500).');
    expect(
      S.apiError('Your session expired. Sign in again.'),
      'Сесія завершилася. Увійдіть знову.',
    );
    // Games, good things and the focus timer.
    expect(S.gameRounds(1), '1 раунд');
    expect(S.gameRounds(3), '3 раунди');
    expect(S.gameRounds(5), '5 раундів');
    expect(S.gameRounds(11), '11 раундів');
    expect(S.gameRounds(22), '22 раунди');
    expect(S.gameName('times_tables'), 'Таблиця множення');
    expect(S.gameName('memory'), 'Пам’ять');
    expect(S.gameName('science'), 'Science');
    expect(S.focusLine(1, 12), '1 сесія · 12 хв');
    expect(S.focusLine(3, 25), '3 сесії · 25 хв');
    expect(S.focusLine(5, 30), '5 сесій · 30 хв');
  });

  testWidgets('the activity card speaks Ukrainian', (tester) async {
    final now = DateTime.now();

    await tester.pumpWidget(
      _wrap(
        Scaffold(
          body: ActivityCard(
            plays: [GamePlay(gameId: 'memory', at: now)],
            timers: [
              TimerSession(
                sessionId: 's1',
                targetMillis: 600000,
                elapsedMillis: 600000,
                startedAt: now,
                endedAt: now,
                status: 'completed',
              ),
            ],
            today: dayKey(now),
          ),
        ),
      ),
    );

    expect(find.text('Ігри сьогодні'), findsOneWidget);
    expect(find.textContaining('1 раунд'), findsOneWidget);
    expect(find.textContaining('Пам’ять ×1'), findsOneWidget);
    expect(find.text('Фокус сьогодні'), findsOneWidget);
    expect(find.textContaining('1 сесія · 10 хв'), findsOneWidget);
  });
}
