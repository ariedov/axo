import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/app_language.dart';
import '../strings.dart';

/// Holds the parent's language choice, persisted across launches.
class LanguageController extends ChangeNotifier {
  LanguageController(this._prefs, {AppLanguage? initial}) {
    // Ukrainian unless the parent picked English; the device locale does not
    // decide, so a phone set to English never hides the Ukrainian UI.
    _language =
        initial ??
        AppLanguage.tryParse(_prefs.getString(_key)) ??
        AppLanguage.fallback;
    S.language = _language;
  }

  static const String _key = 'axo_parent_language';

  final SharedPreferences _prefs;
  late AppLanguage _language;

  AppLanguage get language => _language;

  Future<void> set(AppLanguage language) async {
    if (language == _language) return;
    _language = language;
    S.language = language;
    notifyListeners();
    await _prefs.setString(_key, language.code);
  }

  Future<void> toggle() =>
      set(_language == AppLanguage.uk ? AppLanguage.en : AppLanguage.uk);
}

/// Exposes the controller to any screen that offers the language button.
class LanguageScope extends InheritedNotifier<LanguageController> {
  const LanguageScope({
    super.key,
    required LanguageController controller,
    required super.child,
  }) : super(notifier: controller);

  static LanguageController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LanguageScope>()?.notifier;
}
