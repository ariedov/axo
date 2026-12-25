import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../state/habit_scope.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets/backup_settings_sheet.dart';
import '../widgets/bonus_points_section.dart';
import '../widgets/completion_bonus_settings_section.dart';
import '../widgets/day_highlight_settings_section.dart';
import '../widgets/game_limit_settings_section.dart';
import '../widgets/language_settings_section.dart';
import '../widgets/parent_goals_sheet.dart';
import '../widgets/parent_link_section.dart';
import '../widgets/parent_tasks_sheet.dart';
import '../widgets/password_settings_sheet.dart';
import '../widgets/penalty_settings_section.dart';
import '../widgets/previous_day_lock_settings_section.dart';
import '../widgets/reminder_settings_section.dart';
import '../widgets/settings_sheet.dart';
import '../widgets/settings_tile.dart';
import '../widgets/timer_history_sheet.dart';

class ParentSettingsScreen extends StatelessWidget {
  const ParentSettingsScreen({super.key});

  void _privacy(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: Text(S.privacy),
        content: Text(S.privacyBody),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: Text(S.ok),
          ),
        ],
      ),
    );
  }

  Future<void> _resetToday(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: Text(S.resetTodayTitle),
        content: Text(S.resetTodayBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(S.cancel),
          ),
          FilledButton(
            key: const Key('reset-today-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(S.resetTodayConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await HabitScope.of(context).resetToday();
    if (!context.mounted) return;
    showParentToast(ScaffoldMessenger.of(context), S.resetTodayDone);
  }

  @override
  Widget build(BuildContext context) {
    final store = HabitScope.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(S.parentSection)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
            children: [
              _GroupHeader(
                S.settingsGroupTasks,
                headerKey: Key('settings-group-tasks'),
                first: true,
              ),
              SettingsTile(
                key: const Key('settings-daily-tasks'),
                title: S.dailyTasks,
                subtitle: S.dailyTasksHint,
                onTap: () => showDailyTasksSheet(context),
              ),
              SettingsTile(
                key: const Key('settings-daily-optional-tasks'),
                title: S.dailyOptionalTasks,
                subtitle: S.dailyOptionalTasksHint,
                onTap: () => showDailyTasksSheet(context, optional: true),
              ),
              SettingsTile(
                key: const Key('settings-goals'),
                title: S.goals,
                subtitle: S.goalsHint,
                onTap: () => showGoalsSettingsSheet(context),
              ),
              SettingsTile(
                key: const Key('previous-day-lock-settings'),
                title: S.autoLockPreviousDays,
                subtitle: store.autoLockPreviousDaysEnabled
                    ? S.autoLockPreviousDaysSubtitle
                    : S.off,
                onTap: () => showPreviousDayLockSettingsSheet(context),
              ),
              _GroupHeader(
                S.settingsGroupPoints,
                headerKey: Key('settings-group-points'),
              ),
              SettingsTile(
                key: const Key('settings-bonus-points'),
                title: S.bonusPoints,
                subtitle: S.bonusPointsSubtitle,
                onTap: () => showBonusPointsSheet(context),
              ),
              SettingsTile(
                key: const Key('completion-bonus-settings'),
                title: S.completionBonus,
                subtitle: S.completionBonusSummary(
                  enabled: store.completionBonusEnabled,
                  points: store.completionBonusPoints,
                  streakEnabled: store.streakBonusEnabled,
                  streakMax: store.streakBonusMaxPoints,
                ),
                onTap: () => showCompletionBonusSettingsSheet(context),
              ),
              SettingsTile(
                key: const Key('penalty-settings'),
                title: S.penaltySettings,
                subtitle:
                    '${S.pointsWord(store.penaltyPoints)} · ${S.strikesProgress(store.strikes, AppConfig.strikesToPenalty)}',
                onTap: () => showPenaltySettingsSheet(context),
              ),
              _GroupHeader(
                S.settingsGroupRoutine,
                headerKey: Key('settings-group-routine'),
              ),
              SettingsTile(
                key: const Key('settings-reminders'),
                title: S.reminders,
                subtitle: store.eveningReminderEnabled
                    ? S.clockTime(
                        store.eveningReminderHour,
                        store.eveningReminderMinute,
                      )
                    : S.off,
                onTap: () => showReminderSettingsSheet(context),
              ),
              SettingsTile(
                key: const Key('day-highlight-settings'),
                title: S.dayHighlightHeading,
                subtitle: store.dayHighlightEnabled
                    ? S.dayHighlightEnabled
                    : S.off,
                onTap: () => showDayHighlightSettingsSheet(context),
              ),
              SettingsTile(
                key: const Key('settings-timer'),
                title: S.timer,
                subtitle: store.timerEnabled
                    ? (store.timerHistory.isEmpty
                          ? S.timerNoHistory
                          : S.recordsWord(store.timerHistory.length))
                    : S.off,
                onTap: () => showTimerHistorySheet(context),
              ),
              SettingsTile(
                key: const Key('game-limit-settings'),
                title: S.gameLimitSettings,
                subtitle: store.gameLimitEnabled
                    ? S.gameLimitSummary(
                        store.rewardedPlays,
                        store.playLimitMinutes,
                      )
                    : S.off,
                onTap: () => showGameLimitSettingsSheet(context),
              ),
              _GroupHeader(
                S.settingsGroupSync,
                headerKey: Key('settings-group-sync'),
              ),
              SettingsTile(
                key: const Key('settings-parent-link'),
                title: S.parentLink,
                subtitle: store.isLinked
                    ? (store.sync.deviceName ?? S.linkConnected)
                    : S.parentLinkSubtitle,
                onTap: () => showParentLinkSheet(context),
              ),
              SettingsTile(
                key: const Key('settings-backup'),
                title: S.backup,
                subtitle: S.backupSubtitle,
                onTap: () => showBackupSettingsSheet(context),
              ),
              _GroupHeader(
                S.settingsGroupApp,
                headerKey: Key('settings-group-app'),
              ),
              SettingsTile(
                key: const Key('settings-language'),
                title: S.languageTitle,
                subtitle: store.language.nativeName,
                onTap: () => showLanguageSettingsSheet(context),
              ),
              SettingsTile(
                key: const Key('settings-password'),
                title: S.parentPassword,
                subtitle: store.hasParentPassword ? S.changePassword : S.off,
                onTap: () => showPasswordSettingsSheet(context),
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: () => _privacy(context),
                child: Text(S.privacy),
              ),
              TextButton(
                key: const Key('settings-reset-today'),
                onPressed: () => _resetToday(context),
                child: Text(S.resetToday),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small muted caption that opens a block of related settings.
class _GroupHeader extends StatelessWidget {
  const _GroupHeader(this.title, {required this.headerKey, this.first = false});

  final String title;
  final Key headerKey;
  final bool first;

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: headerKey,
      padding: EdgeInsets.fromLTRB(6, first ? 4 : 18, 6, 8),
      child: Text(
        title.toUpperCase(),
        style: const TextStyle(
          color: AppColors.muted,
          fontWeight: FontWeight.w900,
          fontSize: 12,
          letterSpacing: 0.9,
        ),
      ),
    );
  }
}
