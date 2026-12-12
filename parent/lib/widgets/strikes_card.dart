import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../strings.dart';
import '../theme.dart';

/// Strikes as the child's phone reports them, plus the parent's own commands.
///
/// The phone is the only writer of `device_state`, so a parent never sets the
/// count directly: tapping a button queues a `strike_commands` row and the
/// phone applies it at the next sync. That is why every command shows whether
/// it is still waiting or already applied.
class StrikesCard extends StatelessWidget {
  const StrikesCard({
    super.key,
    required this.count,
    required this.threshold,
    this.penaltyPoints,
    this.strikeDay,
    this.commands = const [],
    this.busy = false,
    this.onAdd,
    this.onClear,
  });

  /// Strikes the phone currently holds; null when it has not uploaded yet.
  final int? count;

  /// How many strikes cost the child [penaltyPoints].
  final int threshold;
  final int? penaltyPoints;

  /// `YYYY-MM-DD` of the last strike, if any.
  final String? strikeDay;

  /// Newest first.
  final List<StrikeCommand> commands;

  /// While a command is on its way to the server.
  final bool busy;

  final VoidCallback? onAdd;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final strikes = count;
    final lastDay = _parseDay(strikeDay);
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
                    Icons.gavel_rounded,
                    size: 20,
                    color: AxoColors.pinkDark,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    S.strikes,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  strikes == null
                      ? '—'
                      : S.strikesCounter(strikes, threshold),
                  key: const Key('strike-count'),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              strikes == null
                  ? S.noUploadYet
                  : (strikes == 0 ? S.noStrikes : S.strikesLong(strikes)),
              style: const TextStyle(fontSize: 14, color: AxoColors.ink),
            ),
            if (lastDay != null) ...[
              const SizedBox(height: 4),
              Text(
                S.strikeDayLabel(lastDay),
                key: const Key('strike-day'),
                style: const TextStyle(fontSize: 13, color: AxoColors.muted),
              ),
            ],
            if (penaltyPoints != null && penaltyPoints! > 0) ...[
              const SizedBox(height: 4),
              Text(
                S.penaltyLine(penaltyPoints!, threshold),
                style: const TextStyle(fontSize: 13, color: AxoColors.muted),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('strike-add'),
                    onPressed: busy ? null : onAdd,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(S.addStrike),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('strike-clear'),
                    onPressed: busy || (strikes ?? 0) == 0 ? null : onClear,
                    icon: const Icon(Icons.backspace_rounded, size: 18),
                    label: Text(S.clearStrikes),
                  ),
                ),
              ],
            ),
            if (commands.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                waiting == 0
                    ? S.recentStrikes
                    : '${S.recentStrikes} · ${S.strikePending} $waiting',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AxoColors.muted,
                ),
              ),
              const SizedBox(height: 6),
              for (final command in commands.take(5))
                _CommandRow(command: command),
            ],
          ],
        ),
      ),
    );
  }

  static DateTime? _parseDay(String? key) {
    if (key == null || key.length < 10) return null;
    final parts = key.substring(0, 10).split('-');
    if (parts.length != 3) return null;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year == null || month == null || day == null) return null;
    return DateTime(year, month, day);
  }
}

class _CommandRow extends StatelessWidget {
  const _CommandRow({required this.command});

  final StrikeCommand command;

  @override
  Widget build(BuildContext context) {
    final pending = command.isPending;
    return Padding(
      key: Key('strike-command-${command.id}'),
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(
            pending ? Icons.schedule_rounded : Icons.check_circle_rounded,
            size: 15,
            color: pending ? AxoColors.muted : AxoColors.mintDark,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              S.strikeCommandLine(
                command.action,
                command.createdAt,
                pending,
                by: command.by,
              ),
              style: TextStyle(
                fontSize: 12.5,
                color: pending ? AxoColors.muted : AxoColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
