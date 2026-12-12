import 'dart:async';

import 'package:axo_parent/data/app_language.dart';
import 'package:axo_parent/strings.dart';

/// The widget tests assert English copy, so pin the UI language for them.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  S.language = AppLanguage.en;
  await testMain();
}
