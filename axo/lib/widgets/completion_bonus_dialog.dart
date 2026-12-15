import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../data/audio_service.dart';
import '../data/today.dart';
import '../state/habit_scope.dart';
import '../state/habit_store.dart';
import '../strings.dart';
import '../theme.dart';
import 'axolotl_mascot.dart';
import 'badge_award_dialog.dart';
import 'day_highlight_dialog.dart';
import 'parent_gate.dart';

Future<void> verifyTaskWithBonus(
  BuildContext context,
  HabitTask task, {
  String? day,
}) async {
  final store = HabitScope.of(context);
  var awarded = false;
  await showParentTaskActions(
    context,
    onAward: () => awarded = true,
    onSendBack: () => store.reject(task.id, day: day),
  );
  if (!awarded || !context.mounted) return;
  HapticFeedback.mediumImpact();
  // Verifying the last waiting task removes the approve button (and possibly
  // this tile) while the award is still being persisted. Capture the
  // navigator up front so the highlight and bonus dialogs can still be shown.
  final navigator = Navigator.of(context);
  final bonus = await store.verify(task.id, day: day);
  if (!navigator.mounted) return;
  await _showCompletionCelebration(navigator, store, bonus: bonus);
}

Future<bool> showApproveCompletedDialog(
  BuildContext context, {
  required int tasks,
  required int points,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      title: Text(S.approveCompletedTitle),
      content: Text(S.approveCompletedConfirm(tasks, points)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(S.cancel),
        ),
        FilledButton(
          key: const Key('approve-completed-confirm'),
          onPressed: () => Navigator.pop(context, true),
          child: Text(S.approveCompleted),
        ),
      ],
    ),
  );
  return confirmed == true;
}

Future<void> verifySubmittedDailyWithBonus(
  BuildContext context, {
  String? day,
}) async {
  if (!await askParent(context, message: S.approveCompletedPrompt)) return;
  if (!context.mounted) return;
  final store = HabitScope.of(context);
  final pending = [
    for (final task in store.tasksOn(day ?? todayStamp(store.now())))
      if (task.isMandatory && task.isSubmitted) task,
  ];
  if (pending.isEmpty) return;
  final points = pending.fold(0, (sum, task) => sum + task.points);
  final confirmed = await showApproveCompletedDialog(
    context,
    tasks: pending.length,
    points: points,
  );
  if (!confirmed || !context.mounted) return;
  HapticFeedback.mediumImpact();
  AudioService.instance.play(SoundEffect.taskComplete);
  // Approving the last waiting task removes this button while the awards are
  // still being persisted, unmounting its context before the bonus is known.
  // Capture the navigator up front so the highlight and bonus dialogs can
  // still be shown.
  final navigator = Navigator.of(context);
  final bonus = await store.verifySubmittedDaily(day: day);
  if (!navigator.mounted) return;
  await _showCompletionCelebration(navigator, store, bonus: bonus);
}

Future<void> _showCompletionCelebration(
  NavigatorState navigator,
  HabitStore store, {
  required int bonus,
}) async {
  final stamp = store.pendingHighlightDay;
  final streakPoints = store.lastStreakBonus;
  if (stamp != null &&
      store.dayHighlightEnabled &&
      store.highlightOn(stamp) == null &&
      navigator.mounted) {
    final note = await showDayHighlightDialog(
      navigator.context,
      today: stamp == todayStamp(store.now()),
    );
    if (note != null) {
      await store.saveDayHighlight(stamp, note);
    }
  }
  if (bonus > 0 && navigator.mounted) {
    await showCompletionBonusDialog(
      navigator.context,
      points: bonus,
      streakPoints: streakPoints,
    );
  }
  if (!navigator.mounted) return;
  final awards = await store.awardNewBadges();
  if (awards.isEmpty || !navigator.mounted) return;
  await showBadgeAwardDialog(navigator.context, awards);
}

Future<void> showCompletionBonusDialog(
  BuildContext context, {
  required int points,
  int streakPoints = 0,
  String? day,
}) {
  final streak = streakPoints < 0
      ? 0
      : (streakPoints > points ? points : streakPoints);
  final base = points - streak;
  AudioService.instance.play(SoundEffect.allDone);
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) {
      return AlertDialog(
        key: const Key('completion-bonus-dialog'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AxolotlMascot(mood: AxolotlMood.happy, size: 140),
            const SizedBox(height: 8),
            Text(
              S.completionBonusTitle,
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 22),
            ),
            if (day != null) ...[
              const SizedBox(height: 4),
              Text(
                S.completionBonusDay(day),
                key: const Key('completion-bonus-day'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: AppColors.tealDark,
                ),
              ),
            ],
            const SizedBox(height: 8),
            if (base > 0)
              Text(
                S.plusPoints(base),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 28,
                  color: AppColors.goldDeep,
                ),
              ),
            if (streak > 0) ...[
              if (base > 0) const SizedBox(height: 4),
              Text(
                S.streakBonusAwarded(streak),
                key: const Key('completion-bonus-streak'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: base > 0 ? 20 : 28,
                  color: base > 0 ? AppColors.tealDark : AppColors.goldDeep,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              S.completionBonusEarned(points),
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800, height: 1.3),
            ),
          ],
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          FilledButton(
            key: const Key('completion-bonus-ok'),
            onPressed: () => Navigator.pop(context),
            child: Text(S.ok),
          ),
        ],
      );
    },
  );
}
