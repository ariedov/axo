import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../strings.dart';
import '../theme.dart';

/// The result of the award/retract dialog: a positive amount plus a reason.
class PointAdjustment {
  const PointAdjustment({required this.amount, required this.title});

  final int amount;
  final String title;
}

/// Points as the child's phone reports them, plus the parent's own point
/// commands. The phone applies each command and reports whether it landed.
class PointsCard extends StatelessWidget {
  const PointsCard({
    super.key,
    this.balance,
    required this.commands,
    this.busy = false,
    this.onAward,
    this.onRetract,
  });

  /// Points the child's phone currently holds; null before the first upload.
  final int? balance;

  /// Newest first.
  final List<PointCommand> commands;

  final bool busy;
  final VoidCallback? onAward;
  final VoidCallback? onRetract;

  @override
  Widget build(BuildContext context) {
    final waiting = commands.where((command) => command.isPending).length;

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
                    Icons.star_rounded,
                    size: 20,
                    color: AxoColors.pinkDark,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    S.points,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  balance == null ? '—' : '${balance!}',
                  key: const Key('points-balance'),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              S.pointsHint,
              style: const TextStyle(fontSize: 13, color: AxoColors.muted),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('points-retract'),
                    onPressed: busy ? null : onRetract,
                    icon: const Icon(
                      Icons.remove_circle_outline_rounded,
                      size: 18,
                    ),
                    label: Text(S.retractPoints),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('points-award'),
                    onPressed: busy ? null : onAward,
                    icon: const Icon(
                      Icons.add_circle_outline_rounded,
                      size: 18,
                    ),
                    label: Text(S.awardPoints),
                  ),
                ),
              ],
            ),
            if (commands.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                waiting == 0
                    ? S.recentPointChanges
                    : '${S.recentPointChanges} · ${S.pointsPending} $waiting',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AxoColors.muted,
                ),
              ),
              const SizedBox(height: 6),
              for (final command in commands.take(5))
                _PointRow(command: command),
            ],
          ],
        ),
      ),
    );
  }
}

class _PointRow extends StatelessWidget {
  const _PointRow({required this.command});

  final PointCommand command;

  @override
  Widget build(BuildContext context) {
    final pending = command.isPending;
    final award = command.isAward;
    return Padding(
      key: Key('point-command-${command.id}'),
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            pending ? Icons.schedule_rounded : Icons.check_circle_rounded,
            size: 15,
            color: pending ? AxoColors.muted : AxoColors.mintDark,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              S.pointCommandLine(
                command.delta,
                command.title,
                command.createdAt,
                pending,
                by: command.by,
              ),
              style: TextStyle(
                fontSize: 12.5,
                color: award ? AxoColors.mintDark : AxoColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Asks for an amount and a reason. Positive awards, negative takes away.
Future<PointAdjustment?> showPointAdjustDialog(
  BuildContext context, {
  required bool award,
}) {
  return showDialog<PointAdjustment>(
    context: context,
    builder: (context) => _PointAdjustDialog(award: award),
  );
}

class _PointAdjustDialog extends StatefulWidget {
  const _PointAdjustDialog({required this.award});

  final bool award;

  @override
  State<_PointAdjustDialog> createState() => _PointAdjustDialogState();
}

class _PointAdjustDialogState extends State<_PointAdjustDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _reason = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(
      PointAdjustment(
        amount: int.parse(_amount.text.trim()),
        title: _reason.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.award ? S.pointsAwardTitle : S.pointsRetractTitle),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              key: const Key('points-amount-field'),
              controller: _amount,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: S.pointsAmountLabel),
              validator: (value) {
                final amount = int.tryParse(value?.trim() ?? '');
                if (amount == null || amount < 1 || amount > 1000) {
                  return S.pointsAmountInvalid;
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('points-reason-field'),
              controller: _reason,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 200,
              decoration: InputDecoration(
                labelText: S.pointsReasonLabel,
                hintText: S.pointsReasonHint,
                counterText: '',
              ),
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? S.pointsReasonRequired
                  : null,
              onFieldSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(S.cancel),
        ),
        FilledButton(
          key: const Key('points-confirm'),
          onPressed: _submit,
          child: Text(widget.award ? S.awardPoints : S.retractPoints),
        ),
      ],
    );
  }
}
