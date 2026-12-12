import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../strings.dart';
import '../theme.dart';
import 'task_icons.dart';

/// One task row: a compact single line that grows only when the title needs a
/// second line.
class TaskTile extends StatelessWidget {
  const TaskTile({
    super.key,
    required this.task,
    required this.onSubmit,
    required this.onUnsubmit,
    required this.onVerify,
    this.enabled = true,
  });

  /// Only the action keeps a fixed height; the card itself is content-sized.
  static const actionHeight = 44.0;

  final HabitTask task;
  final VoidCallback onSubmit;
  final VoidCallback onUnsubmit;
  final VoidCallback onVerify;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = switch (task.status) {
      TaskStatus.pending => (AppColors.card, AppColors.blush),
      TaskStatus.submitted => (AppColors.waiting, const Color(0xFFFFD27A)),
      TaskStatus.verified => (AppColors.done, AppColors.teal),
    };

    final text = Theme.of(context).textTheme;
    final titleStyle = text.titleMedium?.copyWith(
      fontWeight: FontWeight.w800,
      height: 1.15,
      decoration: task.isVerified ? TextDecoration.lineThrough : null,
    );
    final metaStyle = text.bodySmall?.copyWith(
      fontWeight: FontWeight.w700,
      height: 1.15,
    );
    final statusStyle = metaStyle?.copyWith(
      color: task.isVerified ? AppColors.tealDark : AppColors.goldDeep,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Material(
        color: colors.$1,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: colors.$2, width: 2),
          ),
          child: Row(
            children: [
              _StatusMark(status: task.status, icon: task.icon),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      task.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: titleStyle,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Text(
                          S.plusPoints(task.points),
                          maxLines: 1,
                          style: metaStyle?.copyWith(
                            color: AppColors.pinkDark,
                          ),
                        ),
                        if (task.status != TaskStatus.pending) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              task.isSubmitted ? S.waiting : S.verified,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: statusStyle,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _Action(
                task: task,
                onSubmit: onSubmit,
                onUnsubmit: onUnsubmit,
                onVerify: onVerify,
                enabled: enabled,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusMark extends StatelessWidget {
  const _StatusMark({required this.status, required this.icon});

  final TaskStatus status;
  final String icon;

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: 16,
      backgroundColor: Colors.white,
      child: switch (status) {
        TaskStatus.verified => const Icon(
          Icons.check_rounded,
          color: AppColors.tealDark,
          size: 20,
        ),
        TaskStatus.submitted => const Icon(
          Icons.hourglass_top_rounded,
          color: AppColors.goldDeep,
          size: 18,
        ),
        TaskStatus.pending => TaskGlyph(icon, size: 20),
      },
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.task,
    required this.onSubmit,
    required this.onUnsubmit,
    required this.onVerify,
    this.enabled = true,
  });

  final HabitTask task;
  final VoidCallback onSubmit;
  final VoidCallback onUnsubmit;
  final VoidCallback onVerify;
  final bool enabled;

  static const _labelStyle = TextStyle(
    fontFamily: 'Nunito',
    fontWeight: FontWeight.w800,
    fontSize: 15,
  );

  ButtonStyle get _buttonStyle => FilledButton.styleFrom(
    minimumSize: const Size(0, TaskTile.actionHeight),
    padding: const EdgeInsets.symmetric(horizontal: 14),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    textStyle: _labelStyle,
  );

  @override
  Widget build(BuildContext context) {
    if (task.isVerified) {
      return const Icon(
        Icons.verified_rounded,
        color: AppColors.tealDark,
        size: 28,
      );
    }

    if (task.isSubmitted) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed: enabled ? onUnsubmit : null,
            tooltip: S.notYet,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 44),
            icon: const Icon(Icons.undo_rounded),
            color: AppColors.muted,
          ),
          FilledButton(
            onPressed: enabled
                ? () {
                    HapticFeedback.selectionClick();
                    onVerify();
                  }
                : null,
            style: _buttonStyle.copyWith(
              backgroundColor: const WidgetStatePropertyAll(AppColors.goldDeep),
            ),
            child: Text(S.verify),
          ),
        ],
      );
    }

    return FilledButton(
      onPressed: enabled
          ? () {
              HapticFeedback.lightImpact();
              onSubmit();
            }
          : null,
      style: _buttonStyle,
      child: Text(S.done),
    );
  }
}
