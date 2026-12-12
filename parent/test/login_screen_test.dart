import 'package:axo_parent/api/axo_api.dart';
import 'package:axo_parent/screens/login_screen.dart';
import 'package:axo_parent/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_api.dart';

Widget _wrap(AxoApi api, {VoidCallback? onSignedIn}) {
  return MaterialApp(
    theme: buildAxoTheme(),
    home: LoginScreen(api: api, onSignedIn: onSignedIn ?? () {}),
  );
}

void main() {
  testWidgets('rejects an invalid email before calling the api', (
    tester,
  ) async {
    final api = FakeAxoApi();
    await tester.pumpWidget(_wrap(api));

    await tester.enterText(find.byKey(const Key('login-email')), 'dad');
    await tester.enterText(find.byKey(const Key('login-password')), 'secret1');
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pump();

    expect(find.text('That does not look like an email.'), findsOneWidget);
    expect(api.signedInEmails, isEmpty);
  });

  testWidgets('requires a password', (tester) async {
    final api = FakeAxoApi();
    await tester.pumpWidget(_wrap(api));

    await tester.enterText(
      find.byKey(const Key('login-email')),
      'dad@axo.local',
    );
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pump();

    expect(find.text('Enter your password.'), findsOneWidget);
    expect(api.signedInEmails, isEmpty);
  });

  testWidgets('signs in and reports the callback', (tester) async {
    final api = FakeAxoApi();
    var signedIn = false;
    await tester.pumpWidget(_wrap(api, onSignedIn: () => signedIn = true));

    await tester.enterText(
      find.byKey(const Key('login-email')),
      'dad@axo.local',
    );
    await tester.enterText(
      find.byKey(const Key('login-password')),
      'Parent12345',
    );
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();

    expect(api.signedInEmails, ['dad@axo.local']);
    expect(signedIn, isTrue);
  });

  testWidgets('shows the api error on wrong credentials', (tester) async {
    final api = FakeAxoApi(signInError: 'Wrong email or password.');
    await tester.pumpWidget(_wrap(api));

    await tester.enterText(
      find.byKey(const Key('login-email')),
      'dad@axo.local',
    );
    await tester.enterText(
      find.byKey(const Key('login-password')),
      'nope-nope',
    );
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();

    expect(find.text('Wrong email or password.'), findsOneWidget);
  });

  testWidgets('tells the parent accounts come from the admin', (tester) async {
    await tester.pumpWidget(_wrap(FakeAxoApi()));
    expect(
      find.textContaining('Accounts are created by the parent admin'),
      findsOneWidget,
    );
    expect(find.text('Sign up'), findsNothing);
  });
}
