import 'package:material_ui/material_ui.dart';

import '../state/habit_scope.dart';
import '../strings.dart';
import '../theme.dart';
import 'settings_sheet.dart';

Future<void> showPreviousDayLockSettingsSheet(BuildContext context) {
  final messenger = ScaffoldMessenger.of(context);
  return showParentSheet(
    context: context,
    builder: (context) => PreviousDayLockSettingsSection(messenger: messenger),
  );
}

class PreviousDayLockSettingsSection extends StatefulWidget {
  const PreviousDayLockSettingsSection({super.key, required this.messenger});

  final ScaffoldMessengerState messenger;

  @override
  State<PreviousDayLockSettingsSection> createState() =>
      _PreviousDayLockSettingsSectionState();
}

class _PreviousDayLockSettingsSectionState
    extends State<PreviousDayLockSettingsSection> {
  var _enabled = true;
  var _seeded = false;
  var _initialEnabled = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_seeded) return;
    _enabled = HabitScope.of(context).autoLockPreviousDaysEnabled;
    _initialEnabled = _enabled;
    _seeded = true;
  }

  bool get _dirty => _enabled != _initialEnabled;

  Future<void> _save() async {
    await HabitScope.of(context).setAutoLockPreviousDaysEnabled(_enabled);
    if (!mounted) return;
    showParentToast(widget.messenger, S.autoLockPreviousDaysSaved);
    Navigator.pop(context);
  }

  Future<void> _lockAllPreviousDays() async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        key: const Key('lock-all-previous-days-dialog'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: Text(S.lockAllPreviousDaysTitle),
        content: Text(S.lockAllPreviousDaysBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(S.cancel),
          ),
          FilledButton(
            key: const Key('lock-all-previous-days-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(S.dayLockConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final locked = await HabitScope.of(context).lockAllPreviousDays();
    if (!mounted) return;
    showParentToast(
      widget.messenger,
      locked == 0
          ? S.lockAllPreviousDaysNone
          : S.lockAllPreviousDaysDone(locked),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SettingsSheetScaffold(
      title: S.autoLockPreviousDays,
      hint: S.autoLockPreviousDaysHint,
      dirty: _dirty,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.blush, width: 2),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      S.autoLockPreviousDays,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  Switch(
                    key: const Key('auto-lock-previous-days-enabled'),
                    value: _enabled,
                    onChanged: (value) => setState(() => _enabled = value),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              key: const Key('lock-all-previous-days'),
              onPressed: _lockAllPreviousDays,
              child: Text(S.lockAllPreviousDays),
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('save-auto-lock-previous-days'),
              onPressed: _save,
              child: Text(S.save),
            ),
          ],
        ),
      ),
    );
  }
}
