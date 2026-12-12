import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api/axo_api.dart';
import 'api/pocketbase_api.dart';
import 'screens/children_screen.dart';
import 'screens/login_screen.dart';
import 'state/language_controller.dart';
import 'strings.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final api = await createPocketBaseApi();
  runApp(AxoParentApp(api: api, language: LanguageController(prefs)));
}

/// The parent companion: sign in, then watch and steer the kids' days.
class AxoParentApp extends StatefulWidget {
  const AxoParentApp({super.key, required this.api, required this.language});

  final AxoApi api;
  final LanguageController language;

  @override
  State<AxoParentApp> createState() => _AxoParentAppState();
}

class _AxoParentAppState extends State<AxoParentApp> {
  late bool _signedIn = widget.api.isSignedIn;

  @override
  Widget build(BuildContext context) {
    return LanguageScope(
      controller: widget.language,
      child: AnimatedBuilder(
        animation: widget.language,
        builder: (context, _) => MaterialApp(
          title: S.appTitle,
          debugShowCheckedModeBanner: false,
          theme: buildAxoTheme(),
          home: _signedIn
              ? ChildrenScreen(
                  api: widget.api,
                  onSignedOut: () => setState(() => _signedIn = false),
                )
              : LoginScreen(
                  api: widget.api,
                  onSignedIn: () => setState(() => _signedIn = true),
                ),
        ),
      ),
    );
  }
}
