import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../state/habit_scope.dart';
import '../strings.dart';
import '../theme.dart';
import 'task_icons.dart';

Future<void> showCompletedGoalsSheet(BuildContext context) {
  return _showGoalsSheet(context, includeActive: false);
}

Future<void> showAllGoalsSheet(BuildContext context) {
  return _showGoalsSheet(context, includeActive: true);
}

Future<void> _showGoalsSheet(
  BuildContext context, {
  required bool includeActive,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (context) => _GoalsSheet(includeActive: includeActive),
  );
}

class CompletedGoalsSheet extends StatelessWidget {
  const CompletedGoalsSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return const _GoalsSheet(includeActive: false);
  }
}

class AllGoalsSheet extends StatelessWidget {
  const AllGoalsSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return const _GoalsSheet(includeActive: true);
  }
}

class _GoalsSheet extends StatelessWidget {
  const _GoalsSheet({required this.includeActive});

  final bool includeActive;

  @override
  Widget build(BuildContext context) {
    final store = HabitScope.of(context);
    final active = includeActive ? store.activeGoals : const <RewardGoal>[];
    final completed = store.completedGoals;
    final isEmpty = active.isEmpty && completed.isEmpty;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.7;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.blush,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                includeActive ? S.allGoals : S.completedGoals,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 20,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                includeActive ? S.allGoalsHint : S.completedGoalsHint,
                style: const TextStyle(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              if (isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    includeActive ? S.noGoalsYet : S.noCompletedGoals,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      if (active.isNotEmpty) ...[
                        _SheetSectionTitle(S.activeGoals),
                        for (final goal in active)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _ActiveGoalRow(
                              goal: goal,
                              points: store.totalPoints,
                            ),
                          ),
                      ],
                      if (completed.isNotEmpty) ...[
                        if (active.isNotEmpty) const SizedBox(height: 6),
                        if (includeActive) _SheetSectionTitle(S.completedGoals),
                        for (final goal in completed)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _CompletedGoalRow(goal: goal),
                          ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetSectionTitle extends StatelessWidget {
  const _SheetSectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          color: AppColors.muted,
          fontSize: 12,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.9,
        ),
      ),
    );
  }
}

class _ActiveGoalRow extends StatelessWidget {
  const _ActiveGoalRow({required this.goal, required this.points});

  final RewardGoal goal;
  final int points;

  @override
  Widget build(BuildContext context) {
    final ready = goal.canAfford(points);
    final remaining = goal.cost - points;

    return Container(
      key: Key('all-goal-${goal.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: ready ? const Color(0xFFFFF6D4) : AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: ready ? AppColors.gold : AppColors.blush,
          width: 2,
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: Colors.white,
            child: TaskGlyph(
              goal.icon,
              size: 22,
              color: ready ? AppColors.goldDeep : AppColors.pinkDark,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  goal.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  S.goalProgress(points, goal.cost),
                  style: TextStyle(
                    color: ready ? AppColors.goldDeep : AppColors.pinkDark,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  ready ? S.goalReady : S.pointsToGo(remaining),
                  style: TextStyle(
                    color: ready ? AppColors.tealDark : AppColors.muted,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          if (ready)
            const Icon(Icons.celebration_rounded, color: AppColors.goldDeep),
        ],
      ),
    );
  }
}

class _CompletedGoalRow extends StatelessWidget {
  const _CompletedGoalRow({required this.goal});

  final RewardGoal goal;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: Key('completed-goal-${goal.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.done,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.teal, width: 2),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: Colors.white,
            child: TaskGlyph(goal.icon, size: 22, color: AppColors.tealDark),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  goal.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  S.pointsWord(goal.cost),
                  style: const TextStyle(
                    color: AppColors.tealDark,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  S.completedGoalOn(goal.completedOn!),
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.check_circle_rounded, color: AppColors.tealDark),
        ],
      ),
    );
  }
}
