import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../util/dates.dart';

/// The child's whole history as a picker: every day the server knows, newest
/// first, all the way back to the first day the app ever reported. Tapping a
/// day shows that day's tasks; the calendar button jumps to any date at all,
/// including days with no record.
class DayPicker extends StatelessWidget {
  const DayPicker({
    super.key,
    required this.days,
    required this.selected,
    required this.today,
    required this.onSelect,
    required this.onPickDate,
  });

  /// Newest first.
  final List<DayRecord> days;
  final String selected;

  /// The child's local day right now, so the newest card can say so.
  final String today;
  final ValueChanged<String> onSelect;
  final VoidCallback onPickDate;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6, right: 6),
          child: IconButton.filledTonal(
            key: const Key('pick-day'),
            tooltip: S.pickDay,
            onPressed: onPickDate,
            icon: const Icon(Icons.calendar_month_rounded),
          ),
        ),
        Expanded(
          child: SizedBox(
            height: 104,
            child: days.isEmpty
                ? Align(
                    alignment: Alignment.topLeft,
                    child: Text(
                      S.noFinishedDays,
                      style: const TextStyle(color: AxoColors.muted),
                    ),
                  )
                : ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: days.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final record = days[index];
                      return _DayCard(
                        record: record,
                        selected: record.day == selected,
                        isToday: record.day == today,
                        onTap: () => onSelect(record.day),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

class _DayCard extends StatelessWidget {
  const _DayCard({
    required this.record,
    required this.selected,
    required this.isToday,
    required this.onTap,
  });

  final DayRecord record;
  final bool selected;
  final bool isToday;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final date = record.date;
    return InkWell(
      key: Key('day-${record.day}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: 104,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: selected ? AxoColors.mint : AxoColors.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? AxoColors.mintDark : AxoColors.blush,
            width: selected ? 2 : 1.5,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    date == null ? record.day : shortDayLabel(date),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                if (record.highlight.isNotEmpty)
                  const Icon(
                    Icons.favorite_rounded,
                    size: 13,
                    color: AxoColors.pinkDark,
                  ),
                if (record.bonus)
                  const Icon(
                    Icons.auto_awesome_rounded,
                    size: 13,
                    color: AxoColors.mintDark,
                  ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              S.doneOfTotal(record.completed, record.total),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: AxoColors.muted),
            ),
            const Spacer(),
            if (isToday)
              Text(
                S.todayWord,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AxoColors.mintDark,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
