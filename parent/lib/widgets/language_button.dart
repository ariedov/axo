import 'package:material_ui/material_ui.dart';

import '../data/app_language.dart';
import '../state/language_controller.dart';
import '../strings.dart';

/// Flips the UI between Ukrainian and English.
class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = LanguageScope.maybeOf(context);
    final next = controller?.language == AppLanguage.uk
        ? AppLanguage.en
        : AppLanguage.uk;
    return TextButton(
      key: const Key('language-toggle'),
      onPressed: controller == null ? null : () => controller.set(next),
      child: Text(
        S.languageShort,
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
    );
  }
}
