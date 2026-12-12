import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../util/dates.dart';

/// The last days the child finished, newest first.
class HistoryStrip extends StatelessWidget {
  const HistoryStrip({super.key, required this.days});

  final List<DayRecord> days;

  @override
  Widget build(BuildContext context) {
    if (days.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          S.noFinishedDays,
          style: const TextStyle(color: AxoColors.muted),
        ),
      );
    }
    return SizedBox(
      height: 148,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: days.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) => _DayCard(record: days[index]),
      ),
    );
  }
}

class _DayCard extends StatelessWidget {
  const _DayCard({required this.record});

  final DayRecord record;

  @override
  Widget build(BuildContext context) {
    final date = record.date;
    return Container(
      width: 132,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AxoColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AxoColors.blush, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                date == null ? record.day : shortDayLabel(date),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              if (record.bonus)
                const Icon(
                  Icons.auto_awesome_rounded,
                  size: 16,
                  color: AxoColors.mintDark,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            S.doneOfTotal(record.completed, record.total),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, color: AxoColors.muted),
          ),
          if (record.bonus)
            Text(
              S.bonusDay,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AxoColors.mintDark,
              ),
            ),
          const SizedBox(height: 4),
          Expanded(
            child: Text(
              record.highlight.isEmpty ? '—' : record.highlight,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: AxoColors.ink),
            ),
          ),
        ],
      ),
    );
  }
}
