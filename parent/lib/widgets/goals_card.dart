import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import 'task_icon.dart';

/// The result of the goal editor: save a draft or remove an existing goal.
class GoalEditorResult {
  const GoalEditorResult.save(this.draft) : remove = false;
  const GoalEditorResult.remove() : draft = null, remove = true;

  final GoalDraft? draft;
  final bool remove;
}

const _goalIconKeys = [
  'gift',
  'star',
  'toys',
  'food',
  'walk',
  'music',
  'book',
  'sport',
  'pet',
  'bed',
];

/// Goals the child is saving points for, with edit and add actions.
///
/// Redeemed goals stay out of the way until the parent asks to see all goals.
class GoalsCard extends StatefulWidget {
  const GoalsCard({
    super.key,
    required this.goals,
    this.points,
    this.busy = false,
    this.onAdd,
    this.onEdit,
    this.onRedeem,
  });

  final List<AxoGoal> goals;

  /// Points the child currently holds, for progress hints in the row.
  final int? points;
  final bool busy;
  final VoidCallback? onAdd;
  final ValueChanged<AxoGoal>? onEdit;
  final ValueChanged<AxoGoal>? onRedeem;

  @override
  State<GoalsCard> createState() => _GoalsCardState();
}

class _GoalsCardState extends State<GoalsCard> {
  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    final active = [
      for (final goal in widget.goals)
        if (!goal.isCompleted) goal,
    ];
    final completed = [
      for (final goal in widget.goals)
        if (goal.isCompleted) goal,
    ];
    final visible = _showAll ? [...active, ...completed] : active;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AxoColors.blush,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.card_giftcard_rounded,
                    size: 20,
                    color: AxoColors.pinkDark,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    S.goals,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('goal-add'),
                  tooltip: S.addGoal,
                  onPressed: widget.busy ? null : widget.onAdd,
                  icon: const Icon(Icons.add_circle_outline_rounded),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              S.goalsHint,
              style: const TextStyle(fontSize: 13, color: AxoColors.muted),
            ),
            const SizedBox(height: 10),
            if (visible.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  widget.goals.isEmpty ? S.noGoalsYet : S.noActiveGoals,
                  style: TextStyle(
                    fontSize: 14,
                    color: AxoColors.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              )
            else
              for (var index = 0; index < visible.length; index++) ...[
                if (index > 0) const Divider(height: 1),
                _GoalRow(
                  goal: visible[index],
                  points: widget.points,
                  onTap: widget.busy || widget.onEdit == null
                      ? null
                      : () => widget.onEdit!(visible[index]),
                  onRedeem: widget.busy || widget.onRedeem == null
                      ? null
                      : () => widget.onRedeem!(visible[index]),
                ),
              ],
            if (completed.isNotEmpty) ...[
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.center,
                child: TextButton.icon(
                  key: const Key('goal-show-all'),
                  onPressed: () => setState(() => _showAll = !_showAll),
                  icon: Icon(
                    _showAll
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 20,
                  ),
                  label: Text(_showAll ? S.showActiveGoals : S.showAllGoals),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _GoalRow extends StatelessWidget {
  const _GoalRow({
    required this.goal,
    required this.points,
    this.onTap,
    this.onRedeem,
  });

  final AxoGoal goal;
  final int? points;
  final VoidCallback? onTap;
  final VoidCallback? onRedeem;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: Key('goal-${goal.goalId}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            TaskGlyph(goal.icon, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    goal.title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    goal.isCompleted
                        ? S.goalRedeemed
                        : '${S.goalCostLine(goal.cost)}'
                              '${points == null ? '' : ' · ${S.goalProgress(points!, goal.cost)}'}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AxoColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            if (goal.isCompleted)
              const Padding(
                padding: EdgeInsets.only(right: 4),
                child: Icon(
                  Icons.celebration_rounded,
                  size: 18,
                  color: AxoColors.gold,
                ),
              )
            else if (onRedeem != null)
              IconButton(
                key: Key('goal-redeem-${goal.goalId}'),
                tooltip: S.markGoalRedeemed,
                onPressed: onRedeem,
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.celebration_rounded,
                  size: 19,
                  color: AxoColors.pinkDark,
                ),
              ),
            if (onTap != null)
              const Icon(Icons.edit_rounded, size: 18, color: AxoColors.muted),
          ],
        ),
      ),
    );
  }
}

Future<GoalEditorResult?> showGoalEditorDialog(
  BuildContext context, {
  AxoGoal? existing,
}) {
  return showDialog<GoalEditorResult>(
    context: context,
    builder: (context) => _GoalEditorDialog(existing: existing),
  );
}

class _GoalEditorDialog extends StatefulWidget {
  const _GoalEditorDialog({this.existing});

  final AxoGoal? existing;

  @override
  State<_GoalEditorDialog> createState() => _GoalEditorDialogState();
}

class _GoalEditorDialogState extends State<_GoalEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title = TextEditingController(
    text: widget.existing?.title ?? '',
  );
  late final TextEditingController _cost = TextEditingController(
    text: '${widget.existing?.cost ?? 50}',
  );
  late String _icon = TaskIcons.canonical(widget.existing?.icon ?? 'gift');

  @override
  void dispose() {
    _title.dispose();
    _cost.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(
      GoalEditorResult.save(
        GoalDraft(
          title: _title.text.trim(),
          cost: int.parse(_cost.text.trim()),
          icon: _icon,
        ),
      ),
    );
  }

  Future<void> _remove() async {
    final goal = widget.existing;
    if (goal == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(S.deleteGoalTitle),
        content: Text(S.deleteGoalBody(goal.title)),
        actions: [
          TextButton(
            key: const Key('goal-remove-cancel'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(S.cancel),
          ),
          FilledButton(
            key: const Key('goal-remove-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(S.deleteGoal),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    Navigator.of(context).pop(const GoalEditorResult.remove());
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    return AlertDialog(
      title: Text(editing ? S.editGoal : S.newGoal),
      content: SizedBox(
        width: 320,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  key: const Key('goal-title-field'),
                  controller: _title,
                  autofocus: true,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(labelText: S.goalTitle),
                  validator: (value) => (value == null || value.trim().isEmpty)
                      ? S.goalTitleRequired
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('goal-cost-field'),
                  controller: _cost,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: S.goalCost),
                  validator: (value) {
                    final cost = int.tryParse(value?.trim() ?? '');
                    if (cost == null || cost < 1 || cost > 10000) {
                      return S.goalCostRange;
                    }
                    return null;
                  },
                  onFieldSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final key in _goalIconKeys)
                      _GoalIconChoice(
                        key: Key('goal-icon-$key'),
                        iconKey: key,
                        selected: _icon == key,
                        onTap: () => setState(() => _icon = key),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        if (editing)
          TextButton(
            key: const Key('goal-remove'),
            onPressed: _remove,
            child: Text(
              S.deleteGoal,
              style: const TextStyle(color: AxoColors.pinkDark),
            ),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(S.cancel),
        ),
        FilledButton(
          key: const Key('goal-save'),
          onPressed: _submit,
          child: Text(S.save),
        ),
      ],
    );
  }
}

class _GoalIconChoice extends StatelessWidget {
  const _GoalIconChoice({
    super.key,
    required this.iconKey,
    required this.selected,
    required this.onTap,
  });

  final String iconKey;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AxoColors.blush : AxoColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? AxoColors.pinkDark : AxoColors.blush,
          width: 2,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(
            TaskIcons.of(iconKey),
            size: 22,
            color: selected ? AxoColors.pinkDark : AxoColors.ink,
          ),
        ),
      ),
    );
  }
}
